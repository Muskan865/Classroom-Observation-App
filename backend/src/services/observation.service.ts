import { and, asc, count, desc, eq, inArray, or, type SQL } from "drizzle-orm";
import { alias } from "drizzle-orm/pg-core";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { observationComments } from "../db/schema/comments.schema.js";
import { notifications } from "../db/schema/notifications.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";
import type {
  ObservableClass,
  ObservationComment,
  ObservationDetail,
  ObservationWriteUp,
  ObservationWriteUpInput,
  ObserverClassHistory,
  ObserverClassObservation,
} from "../types/observation.js";
import { toObservationStatus } from "../types/observationStatus.js";
import type { ServiceResult } from "../types/serviceResult.js";
import { compareGrades } from "../utils/grade.util.js";
import { notifyObservationSubmitted } from "./notification.service.js";
import { isUuid } from "../utils/uuid.util.js";

const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;

function isValidDate(value: string): boolean {
  if (!ISO_DATE.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().startsWith(value);
}

function today(): string {
  return new Date().toISOString().slice(0, 10);
}

/** The columns are unbounded `text`, so the cap is ours to set — an
 *  unbounded field from a client is a denial-of-service waiting to happen. */
const MAX_FIELD = 5000;

const WRITE_UP_KEYS = [
  "strengths",
  "areasForImprovement",
  "actionItems",
  "overallSummary",
] as const;

/**
 * Reads the write-up fields out of a request body.
 *
 * Only keys actually present are returned, which is what makes a partial save
 * possible: an absent key leaves the column alone, while an explicit null
 * clears it. Blank strings are folded to null so a cleared textarea and an
 * untouched one end up the same in the database.
 */
function readWriteUp(
  body: unknown,
): ServiceResult<Partial<ObservationWriteUp>> {
  if (typeof body !== "object" || body === null) {
    return { ok: false, status: 400, message: "A JSON body is required" };
  }

  const source = body as Record<string, unknown>;
  const fields: Partial<ObservationWriteUp> = {};

  for (const key of WRITE_UP_KEYS) {
    if (!(key in source)) continue;

    const value = source[key];
    if (value === null) {
      fields[key] = null;
      continue;
    }

    if (typeof value !== "string") {
      return { ok: false, status: 400, message: `${key} must be a string or null` };
    }

    const trimmed = value.trim();
    if (trimmed.length > MAX_FIELD) {
      return {
        ok: false,
        status: 400,
        message: `${key} must be ${MAX_FIELD} characters or fewer`,
      };
    }

    fields[key] = trimmed === "" ? null : trimmed;
  }

  return { ok: true, data: fields };
}

/**
 * True when every section would still be empty once [changes] are applied.
 *
 * An absent key leaves the stored value in place, so this has to consider both
 * — which is what makes it correct for a submit that sends nothing as well as
 * one that clears the only section that had content.
 */
function isBlankAfter(
  current: ObservationWriteUp,
  changes: Partial<ObservationWriteUp>,
): boolean {
  return WRITE_UP_KEYS.every((key) => {
    const value = key in changes ? changes[key] : current[key];
    return (value ?? "").trim() === "";
  });
}

/**
 * The task, only if it belongs to this observer.
 *
 * A task that exists but is someone else's comes back the same as one that
 * does not exist, so a caller cannot probe for ids they are not entitled to —
 * the same rule `findOwnedObservation` follows on the teacher side.
 */
function findOwnedTask(observerId: string, taskId: string) {
  const teacher = alias(users, "teacher");

  return db
    .select({
      id: observationTasks.id,
      classAssignmentId: observationTasks.classAssignmentId,
      dueDate: observationTasks.dueDate,
      teacherId: classAssignments.teacherId,
      teacherName: teacher.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      campusName: branches.name,
    })
    .from(observationTasks)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observationTasks.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(branches, eq(branches.id, classes.branchId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .where(
      and(
        eq(observationTasks.id, taskId),
        eq(observationTasks.observerId, observerId),
      ),
    )
    .limit(1);
}

/**
 * What a colleague is allowed to see: an observation its author has shared.
 *
 * A draft stays private to whoever is writing it, so it is filtered out in SQL
 * rather than returned and hidden — for any other reader it simply does not
 * exist.
 */
const SHARED_STATUSES = ["submitted", "acknowledged"] as const;

/**
 * Rows this observer may read.
 *
 * Their own work whatever state it is in, plus anything a colleague has
 * submitted. Reading is campus-wide because a class is observed by whoever is
 * free, and a follow-up is worthless if it cannot see what came before.
 * Writing stays author-only — see [findOwnedObservation].
 */
function readableBy(observerId: string) {
  return or(
    eq(observations.observerId, observerId),
    inArray(observations.status, [...SHARED_STATUSES]),
  );
}

/**
 * The observation and its class context, subject to [visibility].
 *
 * The observer is reached through `observations.observer_id`, not the task: a
 * self-initiated observation has no task, and going through one would drop
 * exactly those rows. The class is reached directly for the same reason, and
 * the task is joined only for what it alone knows — the due date and who
 * assigned it. A row the caller may not see reads as missing, not forbidden.
 */
function findObservation(observationId: string, visibility: SQL | undefined) {
  const teacher = alias(users, "teacher");
  const observer = alias(users, "observer");
  const assigner = alias(users, "assigner");

  return db
    .select({
      id: observations.id,
      taskId: observations.taskId,
      classAssignmentId: observations.classAssignmentId,
      status: observations.status,
      observationDate: observations.observationDate,
      dueDate: observationTasks.dueDate,
      assignedByName: assigner.name,
      startedAt: observations.startedAt,
      submittedAt: observations.submittedAt,
      acknowledgedAt: observations.acknowledgedAt,
      strengths: observations.strengths,
      areasForImprovement: observations.areasForImprovement,
      actionItems: observations.actionItems,
      overallSummary: observations.overallSummary,
      teacherId: classAssignments.teacherId,
      teacherName: teacher.name,
      observerId: observations.observerId,
      observerName: observer.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      campusName: branches.name,
    })
    .from(observations)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observations.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(branches, eq(branches.id, classes.branchId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .innerJoin(observer, eq(observer.id, observations.observerId))
    .leftJoin(observationTasks, eq(observationTasks.id, observations.taskId))
    .leftJoin(assigner, eq(assigner.id, observationTasks.assignedBy))
    .where(and(eq(observations.id, observationId), visibility));
}

/**
 * The observation, only if this observer wrote it — the guard every write
 * goes through. Deliberately unchanged by campus-wide reading: seeing a
 * colleague's write-up must never imply editing, submitting or deleting it.
 */
function findOwnedObservation(observerId: string, observationId: string) {
  return findObservation(
    observationId,
    eq(observations.observerId, observerId),
  );
}

/** The observation, if this observer may read it. Reads only. */
function findReadableObservation(observerId: string, observationId: string) {
  return findObservation(observationId, readableBy(observerId));
}

/**
 * The class posting, only if this observer could observe it.
 *
 * The rule is the one `createObservationTask` already enforces: an observer
 * covers their own campus. That is wider than "classes you hold a task on",
 * which is the point — a self-initiated observation exists precisely because
 * no assignment was raised.
 */
async function findObservableClass(
  observerId: string,
  classAssignmentId: string,
): Promise<ServiceResult<{
  id: string;
  isActive: boolean;
  teacherId: string;
  teacherName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  campusName: string;
}>> {
  const [observer] = await db
    .select({ branchId: users.branchId })
    .from(users)
    .where(eq(users.id, observerId))
    .limit(1);

  const teacher = alias(users, "teacher");

  const [posting] = await db
    .select({
      id: classAssignments.id,
      isActive: classAssignments.isActive,
      branchId: classes.branchId,
      teacherId: classAssignments.teacherId,
      teacherName: teacher.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      campusName: branches.name,
    })
    .from(classAssignments)
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(branches, eq(branches.id, classes.branchId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .where(eq(classAssignments.id, classAssignmentId))
    .limit(1);

  if (!posting) {
    return { ok: false, status: 404, message: "Class assignment not found" };
  }

  // A campus the observer does not cover reads as "not found" rather than
  // "forbidden", so the id cannot be probed for.
  if (!observer?.branchId || observer.branchId !== posting.branchId) {
    return { ok: false, status: 404, message: "Class assignment not found" };
  }

  // `isActive` is returned rather than judged here: writing a new observation
  // against a closed posting is refused, but its past history stays readable.
  return { ok: true, data: posting };
}

function toDetail(row: {
  id: string;
  taskId: string | null;
  classAssignmentId: string;
  status: string | null;
  observationDate: string;
  dueDate: string | null;
  assignedByName: string | null;
  startedAt: Date | null;
  submittedAt: Date | null;
  acknowledgedAt: Date | null;
  strengths: string | null;
  areasForImprovement: string | null;
  actionItems: string | null;
  overallSummary: string | null;
  teacherName: string;
  observerName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  campusName: string;
  // The chain and "is this mine" are supplied by the caller, which knows who
  // is asking.
}): Omit<ObservationDetail, "comments" | "isOwn"> {
  return {
    id: row.id,
    taskId: row.taskId,
    classAssignmentId: row.classAssignmentId,
    status: toObservationStatus(row.status),
    observationDate: row.observationDate,
    dueDate: row.dueDate,
    assignedByName: row.assignedByName,
    teacherName: row.teacherName,
    observerName: row.observerName,
    subject: row.subject,
    gradeLevel: row.gradeLevel,
    academicYear: row.academicYear,
    campusName: row.campusName,
    startedAt: row.startedAt?.toISOString() ?? null,
    submittedAt: row.submittedAt?.toISOString() ?? null,
    acknowledgedAt: row.acknowledgedAt?.toISOString() ?? null,
    strengths: row.strengths,
    areasForImprovement: row.areasForImprovement,
    actionItems: row.actionItems,
    overallSummary: row.overallSummary,
  };
}

/**
 * The chain on an observation, oldest first.
 *
 * Same query as the teacher's `listComments` — the chain is shared, so both
 * sides read it identically. Only who is allowed to ask differs, and that is
 * settled by the ownership lookup before this runs.
 */
function listComments(observationId: string) {
  return db
    .select({
      id: observationComments.id,
      authorId: observationComments.authorId,
      authorName: users.name,
      authorRole: users.role,
      createdAt: observationComments.createdAt,
      content: observationComments.content,
    })
    .from(observationComments)
    .innerJoin(users, eq(users.id, observationComments.authorId))
    .where(eq(observationComments.observationId, observationId))
    .orderBy(asc(observationComments.createdAt));
}

function toComment(row: {
  id: string;
  authorId: string;
  authorName: string;
  authorRole: "coordinator" | "supervisor" | "teacher";
  createdAt: Date;
  content: string;
}): ObservationComment {
  return {
    id: row.id,
    authorId: row.authorId,
    authorName: row.authorName,
    authorRole: row.authorRole,
    createdAt: row.createdAt.toISOString(),
    content: row.content,
  };
}

/**
 * One observation, readable by anyone on its campus once submitted.
 *
 * This is the only place the read scope is wider than the write scope — every
 * mutation below still goes through [findOwnedObservation].
 */
export async function getObservation(
  observerId: string,
  observationId: string,
): Promise<ServiceResult<ObservationDetail>> {
  const [row] = await findReadableObservation(observerId, observationId);
  if (!row) return { ok: false, status: 404, message: "Observation not found" };

  const comments = await listComments(observationId);

  return {
    ok: true,
    data: {
      ...toDetail(row),
      isOwn: row.observerId === observerId,
      comments: comments.map(toComment),
    },
  };
}

/**
 * Every observation this observer has written for one class, newest first.
 *
 * Scoped on `observations.class_assignment_id` and `observer_id` rather than
 * through the task, so self-initiated work appears alongside assigned work.
 * Access to the class itself follows the campus rule — the observer may have
 * observed a class no assignment was ever raised for.
 *
 * Unlike the dashboard this starts at `observations`: a task with nothing
 * written has no history to show, and the caller already knows about it from
 * the subject card that got them here.
 */
export async function listClassObservations(
  observerId: string,
  classAssignmentId: string,
): Promise<ServiceResult<ObserverClassHistory>> {
  const found = await findObservableClass(observerId, classAssignmentId);
  if (!found.ok) return found;

  const posting = found.data;
  const assigner = alias(users, "assigner");
  const observer = alias(users, "observer");

  // Campus-wide, minus other people's drafts. Access to the class was already
  // settled by `findObservableClass`; this decides what within it is readable.
  const scope = and(
    eq(observations.classAssignmentId, classAssignmentId),
    readableBy(observerId),
  );

  const [rows, commentRows] = await Promise.all([
    db
      .select({
        id: observations.id,
        taskId: observations.taskId,
        status: observations.status,
        observationDate: observations.observationDate,
        dueDate: observationTasks.dueDate,
        assignedByName: assigner.name,
        observerId: observations.observerId,
        observerName: observer.name,
        submittedAt: observations.submittedAt,
        acknowledgedAt: observations.acknowledgedAt,
        strengths: observations.strengths,
        areasForImprovement: observations.areasForImprovement,
        actionItems: observations.actionItems,
        overallSummary: observations.overallSummary,
      })
      .from(observations)
      .innerJoin(observer, eq(observer.id, observations.observerId))
      .leftJoin(observationTasks, eq(observationTasks.id, observations.taskId))
      .leftJoin(assigner, eq(assigner.id, observationTasks.assignedBy))
      .where(scope)
      .orderBy(desc(observations.observationDate)),

    // Counted in one grouped pass rather than per row, so the list costs two
    // queries however long the history gets.
    db
      .select({
        observationId: observationComments.observationId,
        total: count(),
      })
      .from(observationComments)
      .innerJoin(
        observations,
        eq(observations.id, observationComments.observationId),
      )
      .where(scope)
      .groupBy(observationComments.observationId),
  ]);

  const countByObservation = new Map(
    commentRows.map((row) => [row.observationId, row.total]),
  );

  const history: ObserverClassObservation[] = rows.map((row) => ({
    id: row.id,
    taskId: row.taskId,
    status: toObservationStatus(row.status),
    observationDate: row.observationDate,
    dueDate: row.dueDate,
    assignedByName: row.assignedByName,
    observerName: row.observerName,
    isOwn: row.observerId === observerId,
    submittedAt: row.submittedAt?.toISOString() ?? null,
    acknowledgedAt: row.acknowledgedAt?.toISOString() ?? null,
    strengths: row.strengths,
    areasForImprovement: row.areasForImprovement,
    actionItems: row.actionItems,
    overallSummary: row.overallSummary,
    commentCount: countByObservation.get(row.id) ?? 0,
  }));

  return {
    ok: true,
    data: {
      classAssignmentId: posting.id,
      teacherName: posting.teacherName,
      subject: posting.subject,
      gradeLevel: posting.gradeLevel,
      academicYear: posting.academicYear,
      campusName: posting.campusName,
      observations: history,
    },
  };
}

/**
 * Starts the write-up for a task: an empty draft, stamped as begun.
 *
 * `observation_date` is `NOT NULL` with no default, so it has to be set here
 * even though nothing has been written yet. It defaults to today — the common
 * case is an observer writing up a lesson they have just sat in on — and can
 * be overridden for a write-up done after the fact.
 */
export async function createObservation(
  observerId: string,
  body: unknown,
): Promise<ServiceResult<ObservationDetail>> {
  if (typeof body !== "object" || body === null) {
    return { ok: false, status: 400, message: "A JSON body is required" };
  }

  const source = body as Record<string, unknown>;

  const rawTaskId = source["taskId"];
  const taskId = typeof rawTaskId === "string" ? rawTaskId.trim() : "";

  const rawClassId = source["classAssignmentId"];
  const classIdFromBody =
    typeof rawClassId === "string" ? rawClassId.trim() : "";

  if (!taskId && !classIdFromBody) {
    return {
      ok: false,
      status: 400,
      message: "Provide a taskId, or a classAssignmentId to observe a class "
        + "without an assignment",
    };
  }

  if ((taskId && !isUuid(taskId)) || (classIdFromBody && !isUuid(classIdFromBody))) {
    return {
      ok: false,
      status: 400,
      message: "taskId and classAssignmentId must be ids",
    };
  }

  const rawDate = source["observationDate"];
  const observationDate =
    (typeof rawDate === "string" ? rawDate.trim() : "") || today();
  if (!isValidDate(observationDate)) {
    return {
      ok: false,
      status: 400,
      message: "observationDate must be a valid YYYY-MM-DD date",
    };
  }

  // An observation records a lesson that happened. Dating one ahead would put
  // work in the teacher's history that nobody has sat in on yet.
  if (observationDate > today()) {
    return {
      ok: false,
      status: 400,
      message: "An observation cannot be dated in the future",
    };
  }

  // Any write-up sent alongside is validated the same way an edit would be,
  // so creating with content and saving over it cannot disagree.
  const parsed = readWriteUp(body);
  if (!parsed.ok) return parsed;

  // Answering an assignment proves ownership through the task; starting one
  // unprompted proves it through the campus rule instead.
  let classAssignmentId: string;

  if (taskId) {
    const [task] = await findOwnedTask(observerId, taskId);
    if (!task) {
      return { ok: false, status: 404, message: "Observation task not found" };
    }
    classAssignmentId = task.classAssignmentId;
  } else {
    const posting = await findObservableClass(observerId, classIdFromBody);
    if (!posting.ok) return posting;
    if (!posting.data.isActive) {
      return {
        ok: false,
        status: 409,
        message: "That class assignment is no longer active",
      };
    }
    classAssignmentId = posting.data.id;
  }

  // Relies on uq_observation_task (task_id). Letting the unique index decide
  // keeps two simultaneous saves from both inserting — a read-then-insert
  // check would leave a window between the two where both see nothing. A
  // self-initiated row stores null there, which the index treats as distinct,
  // so any number of them coexist for the same class.
  const [created] = await db
    .insert(observations)
    .values({
      taskId: taskId || null,
      classAssignmentId,
      observerId,
      observationDate,
      startedAt: new Date(),
      status: "draft",
      ...parsed.data,
    })
    .onConflictDoNothing({ target: observations.taskId })
    .returning({ id: observations.id });

  if (!created) {
    return {
      ok: false,
      status: 409,
      message: "An observation has already been started for this task",
    };
  }

  return getObservation(observerId, created.id);
}

/**
 * Removes the observation, up until the teacher has acknowledged it.
 *
 * Acknowledgement is the point it stops being the observer's alone: the
 * teacher has read it and may have replied, so from then on it is a shared
 * record rather than a draft the author can withdraw.
 *
 * The task, if there was one, is deliberately left alone: with the write-up
 * gone the dashboard's left join finds no observation row and reports the task
 * as `not_started` again, which is the intended outcome rather than a side
 * effect to correct.
 *
 * Notifications are cleared in the same transaction. `notifications` has no
 * foreign key to `observations`, so nothing else would remove them, and an
 * alert that opens a deleted observation is worse than no alert at all.
 * Comments go with it through the schema's own cascade.
 */
export async function deleteObservation(
  observerId: string,
  observationId: string,
): Promise<ServiceResult<{ taskId: string | null }>> {
  const [row] = await findOwnedObservation(observerId, observationId);
  if (!row) return { ok: false, status: 404, message: "Observation not found" };

  if (row.status === "acknowledged") {
    return {
      ok: false,
      status: 409,
      message:
        "This observation has been acknowledged by the teacher and can no "
        + "longer be deleted",
    };
  }

  await db.transaction(async (tx) => {
    await tx
      .delete(notifications)
      .where(eq(notifications.observationId, observationId));

    await tx.delete(observations).where(eq(observations.id, observationId));
  });

  return { ok: true, data: { taskId: row.taskId } };
}

/**
 * The classes this observer may write a self-initiated observation against —
 * every active posting on their campus, whether or not a task exists.
 *
 * Where a class does have an unstarted task, its id comes back too, so the app
 * can start from the assignment rather than beside it.
 */
export async function listObservableClasses(
  observerId: string,
): Promise<ObservableClass[]> {
  const [observer] = await db
    .select({ branchId: users.branchId })
    .from(users)
    .where(eq(users.id, observerId))
    .limit(1);

  if (!observer?.branchId) return [];

  const teacher = alias(users, "teacher");

  const rows = await db
    .select({
      id: classAssignments.id,
      teacherName: teacher.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      openTaskId: observationTasks.id,
      dueDate: observationTasks.dueDate,
      observationId: observations.id,
    })
    .from(classAssignments)
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .leftJoin(
      observationTasks,
      and(
        eq(observationTasks.classAssignmentId, classAssignments.id),
        eq(observationTasks.observerId, observerId),
      ),
    )
    .leftJoin(observations, eq(observations.taskId, observationTasks.id))
    .where(
      and(
        eq(classes.branchId, observer.branchId),
        eq(classAssignments.isActive, true),
      ),
    );

  // One row per class. The left joins can repeat a class when it carries
  // several tasks, so the first unstarted one wins and the rest collapse.
  const byClass = new Map<string, ObservableClass>();

  for (const row of rows) {
    const open = row.observationId === null ? row.openTaskId : null;
    const existing = byClass.get(row.id);

    if (!existing) {
      byClass.set(row.id, {
        id: row.id,
        teacherName: row.teacherName,
        subject: row.subject,
        gradeLevel: row.gradeLevel,
        academicYear: row.academicYear,
        openTaskId: open,
        dueDate: open ? row.dueDate : null,
      });
    } else if (existing.openTaskId === null && open !== null) {
      existing.openTaskId = open;
      existing.dueDate = row.dueDate;
    }
  }

  return [...byClass.values()].sort(
    (a, b) =>
      compareGrades(a.gradeLevel, b.gradeLevel) ||
      a.subject.localeCompare(b.subject),
  );
}

/**
 * Saves a partial write-up. Draft only.
 *
 * The `status = 'draft'` test lives in the `WHERE` clause rather than in a
 * separate read, so the check and the write are one statement: a submit landing
 * between the two cannot let an edit through. Nothing here notifies anyone —
 * saving a draft is private to the observer until they submit.
 */
export async function updateObservation(
  observerId: string,
  observationId: string,
  body: unknown,
): Promise<ServiceResult<ObservationDetail>> {
  const parsed = readWriteUp(body);
  if (!parsed.ok) return parsed;

  if (Object.keys(parsed.data).length === 0) {
    return {
      ok: false,
      status: 400,
      message: `Provide at least one of: ${WRITE_UP_KEYS.join(", ")}`,
    };
  }

  const [row] = await findOwnedObservation(observerId, observationId);
  if (!row) return { ok: false, status: 404, message: "Observation not found" };

  const updated = await db
    .update(observations)
    .set(parsed.data)
    .where(
      and(eq(observations.id, observationId), eq(observations.status, "draft")),
    )
    .returning({ id: observations.id });

  if (updated.length === 0) {
    return {
      ok: false,
      status: 409,
      message: "This observation has been submitted and can no longer be edited",
    };
  }

  return getObservation(observerId, observationId);
}

/**
 * Saves any last edits and submits, in one statement.
 *
 * A transaction is not needed here: the fields, the status and the timestamp
 * are all columns of the same row, so a single `UPDATE` is already atomic.
 * Guarding on `status = 'draft'` in the `WHERE` makes it a compare-and-swap —
 * of two simultaneous submits, exactly one updates a row and the other gets
 * back nothing and is told so.
 */
export async function submitObservation(
  observerId: string,
  observationId: string,
  body: unknown,
): Promise<ServiceResult<ObservationDetail>> {
  const parsed = readWriteUp(body);
  if (!parsed.ok) return parsed;

  const [row] = await findOwnedObservation(observerId, observationId);
  if (!row) return { ok: false, status: 404, message: "Observation not found" };

  // Judged on what the row would hold afterwards, not on the request alone: a
  // submit that sends no fields still has to answer for what was saved
  // earlier, and one that blanks the last section must not slip through.
  if (isBlankAfter(row, parsed.data)) {
    return {
      ok: false,
      status: 400,
      message:
        "Write at least one section before submitting — an empty observation "
        + "gives the teacher nothing to review",
    };
  }

  const updated = await db
    .update(observations)
    .set({ ...parsed.data, status: "submitted", submittedAt: new Date() })
    .where(
      and(eq(observations.id, observationId), eq(observations.status, "draft")),
    )
    .returning({ id: observations.id });

  if (updated.length === 0) {
    return {
      ok: false,
      status: 409,
      message: "This observation has already been submitted",
    };
  }

  // Best effort: the submission stands even if the alert cannot be written.
  try {
    await notifyObservationSubmitted({
      observationId,
      taskId: row.taskId,
      teacherId: row.teacherId,
      observerName: row.observerName,
      teacherName: row.teacherName,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
    });
  } catch (error) {
    console.error("Failed to raise observation_submitted notification:", error);
  }

  return getObservation(observerId, observationId);
}

export type { ObservationWriteUpInput };
