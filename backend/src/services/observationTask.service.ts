import { and, asc, desc, eq, ilike, isNull, ne, or, sql } from "drizzle-orm";
import { alias } from "drizzle-orm/pg-core";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { notifications } from "../db/schema/notifications.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";
import type {
  AssignmentOptionClass,
  AssignmentOptionObserver,
  AssignmentOptions,
  CampusAssignmentOptions,
  CreateObservationTaskInput,
  DeleteObservationTaskResult,
  ObservationListFilters,
  ObservationListItem,
  ObservationTaskResult,
  UpdateObservationTaskInput,
} from "../types/observationTask.js";
import { toObservationStatus } from "../types/observationStatus.js";
import { notifyObservationAssigned } from "./notification.service.js";
import { compareGrades } from "../utils/grade.util.js";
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

/** Everything a coordinator needs to fill in the "new assignment" form:
 *  the observers and the teacher/class postings available per campus. */
export async function listAssignmentOptions(): Promise<AssignmentOptions> {
  const teacher = alias(users, "teacher");

  const [branchRows, observerRows, assignmentRows] = await Promise.all([
    db
      .select({ id: branches.id, name: branches.name })
      .from(branches)
      .orderBy(asc(branches.name)),

    db
      .select({ id: users.id, name: users.name, branchId: users.branchId })
      .from(users)
      .where(and(eq(users.role, "supervisor"), eq(users.isActive, true)))
      .orderBy(asc(users.name)),

    db
      .select({
        id: classAssignments.id,
        branchId: classes.branchId,
        subject: classes.subject,
        gradeLevel: classes.gradeLevel,
        academicYear: classes.academicYear,
        teacherName: teacher.name,
      })
      .from(classAssignments)
      .innerJoin(classes, eq(classes.id, classAssignments.classId))
      .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
      // A deactivated teacher keeps their postings so their history stays
      // readable, but nobody should be booked to observe them.
      .where(and(eq(classAssignments.isActive, true), eq(teacher.isActive, true))),
  ]);

  const observersByBranch = new Map<string, AssignmentOptionObserver[]>();
  for (const row of observerRows) {
    if (!row.branchId) continue;
    const entry = observersByBranch.get(row.branchId) ?? [];
    entry.push({ id: row.id, name: row.name });
    observersByBranch.set(row.branchId, entry);
  }

  const classesByBranch = new Map<string, AssignmentOptionClass[]>();
  for (const row of assignmentRows) {
    const entry = classesByBranch.get(row.branchId) ?? [];
    entry.push({
      id: row.id,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
      academicYear: row.academicYear,
      teacherName: row.teacherName,
    });
    classesByBranch.set(row.branchId, entry);
  }

  const campuses: CampusAssignmentOptions[] = branchRows.map((branch) => ({
    id: branch.id,
    name: branch.name,
    observers: observersByBranch.get(branch.id) ?? [],
    classAssignments: (classesByBranch.get(branch.id) ?? []).sort(
      (a, b) =>
        compareGrades(a.gradeLevel, b.gradeLevel) ||
        a.teacherName.localeCompare(b.teacherName) ||
        a.subject.localeCompare(b.subject),
    ),
  }));

  return { campuses };
}

/** `LIKE` wildcards typed into the search box are matched literally. */
function escapeLike(value: string): string {
  return value.replace(/[\\%_]/g, (match) => `\\${match}`);
}

/**
 * Everything the coordinator oversees, newest first.
 *
 * Two disjoint halves rather than one join: assignments nobody has written up
 * yet, and every observation that exists. The second half is reached through
 * `observations.class_assignment_id`, so an observation the observer raised on
 * their own initiative — which has no task at all — appears here too. Joining
 * everything through `observation_tasks` would show only assigned work, which
 * is precisely the oversight gap this closes.
 */
export async function listObservations(
  filters: ObservationListFilters,
): Promise<ObservationListItem[]> {
  const teacher = alias(users, "teacher");
  const observer = alias(users, "observer");

  const search = filters.search?.trim();
  const pattern = search ? `%${escapeLike(search)}%` : null;

  /** Shared by both halves — they join `classes` and `teacher` alike. */
  function commonFilters() {
    const conditions = [];
    if (filters.branchId) {
      conditions.push(eq(classes.branchId, filters.branchId));
    }
    if (pattern) {
      const match = or(
        ilike(teacher.name, pattern),
        ilike(classes.gradeLevel, pattern),
        ilike(classes.subject, pattern),
      );
      if (match) conditions.push(match);
    }
    return conditions;
  }

  // A status filter selects one half outright: `not_started` exists only as a
  // task without a write-up, and the other statuses only as a written one.
  // A draft is the observer's own unfinished work, so it belongs to neither —
  // the coordinator sees a write-up once it has been submitted.
  const wantsUnstarted =
    filters.status === undefined || filters.status === "not_started";
  const wantsWritten =
    filters.status !== "not_started" && filters.status !== "draft";

  const [unstarted, written] = await Promise.all([
    wantsUnstarted
      ? db
          .select({
            id: observationTasks.id,
            teacherName: teacher.name,
            observerName: observer.name,
            subject: classes.subject,
            gradeLevel: classes.gradeLevel,
            academicYear: classes.academicYear,
            branchId: classes.branchId,
            branchName: branches.name,
            dueDate: observationTasks.dueDate,
          })
          .from(observationTasks)
          .innerJoin(
            classAssignments,
            eq(classAssignments.id, observationTasks.classAssignmentId),
          )
          .innerJoin(classes, eq(classes.id, classAssignments.classId))
          .innerJoin(branches, eq(branches.id, classes.branchId))
          .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
          .innerJoin(observer, eq(observer.id, observationTasks.observerId))
          .leftJoin(observations, eq(observations.taskId, observationTasks.id))
          .where(and(isNull(observations.id), ...commonFilters()))
      : [],

    wantsWritten
      ? db
          .select({
            id: observations.taskId,
            observationId: observations.id,
            teacherName: teacher.name,
            observerName: observer.name,
            subject: classes.subject,
            gradeLevel: classes.gradeLevel,
            academicYear: classes.academicYear,
            branchId: classes.branchId,
            branchName: branches.name,
            dueDate: observationTasks.dueDate,
            observationDate: observations.observationDate,
            status: observations.status,
          })
          .from(observations)
          .innerJoin(
            classAssignments,
            eq(classAssignments.id, observations.classAssignmentId),
          )
          .innerJoin(classes, eq(classes.id, classAssignments.classId))
          .innerJoin(branches, eq(branches.id, classes.branchId))
          .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
          // The observer is named on the observation, not the task — a
          // self-initiated row has no task to ask.
          .innerJoin(observer, eq(observer.id, observations.observerId))
          .leftJoin(
            observationTasks,
            eq(observationTasks.id, observations.taskId),
          )
          .where(
            and(
              ne(observations.status, "draft"),
              filters.status && filters.status !== "not_started"
                ? eq(observations.status, filters.status)
                : undefined,
              ...commonFilters(),
            ),
          )
      : [],
  ]);

  return [
    ...unstarted.map((row) => ({
      id: row.id,
      observationId: null,
      teacherName: row.teacherName,
      observerName: row.observerName,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
      academicYear: row.academicYear,
      branchId: row.branchId,
      branchName: row.branchName,
      dueDate: row.dueDate,
      observationDate: null,
      // Nothing has happened yet, so the deadline is the only date to show.
      date: row.dueDate,
      status: toObservationStatus(null),
    })),
    ...written.map((row) => ({
      id: row.id,
      observationId: row.observationId,
      teacherName: row.teacherName,
      observerName: row.observerName,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
      academicYear: row.academicYear,
      branchId: row.branchId,
      branchName: row.branchName,
      dueDate: row.dueDate,
      observationDate: row.observationDate,
      date: row.observationDate,
      status: toObservationStatus(row.status),
    })),
  ].sort((a, b) => b.date.localeCompare(a.date));
}

export async function createObservationTask(
  input: CreateObservationTaskInput,
  /** The coordinator raising the assignment — recorded as its provenance.
   *  The column is nullable for rows that predate it, but every assignment
   *  made from here on names its author. */
  assignedBy: string,
): Promise<ObservationTaskResult> {
  const classAssignmentId = input.classAssignmentId?.trim();
  const observerId = input.observerId?.trim();
  const dueDate = input.dueDate?.trim();

  if (!classAssignmentId || !observerId || !dueDate) {
    return {
      ok: false,
      status: 400,
      message: "classAssignmentId, observerId and dueDate are required",
    };
  }

  if (!isUuid(classAssignmentId) || !isUuid(observerId)) {
    return {
      ok: false,
      status: 400,
      message: "classAssignmentId and observerId must be ids",
    };
  }

  if (!isValidDate(dueDate)) {
    return { ok: false, status: 400, message: "dueDate must be a valid YYYY-MM-DD date" };
  }

  // Work cannot be booked into the past. Compared as ISO text, which orders
  // the same way as the dates themselves.
  if (dueDate < today()) {
    return {
      ok: false,
      status: 400,
      message: "The due date cannot be in the past",
    };
  }

  const teacher = alias(users, "teacher");

  const [assignment] = await db
    .select({
      id: classAssignments.id,
      isActive: classAssignments.isActive,
      branchId: classes.branchId,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      teacherName: teacher.name,
      teacherIsActive: teacher.isActive,
    })
    .from(classAssignments)
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .where(eq(classAssignments.id, classAssignmentId))
    .limit(1);

  if (!assignment) {
    return { ok: false, status: 404, message: "Class assignment not found" };
  }

  if (!assignment.isActive) {
    return {
      ok: false,
      status: 409,
      message: "That class assignment is no longer active",
    };
  }

  if (!assignment.teacherIsActive) {
    return {
      ok: false,
      status: 409,
      message: `${assignment.teacherName}'s account is deactivated`,
    };
  }

  const [observer] = await db
    .select({
      id: users.id,
      name: users.name,
      role: users.role,
      branchId: users.branchId,
      isActive: users.isActive,
    })
    .from(users)
    .where(eq(users.id, observerId))
    .limit(1);

  if (!observer || observer.role !== "supervisor" || !observer.isActive) {
    return { ok: false, status: 404, message: "Observer not found" };
  }

  // An observer only covers their own campus.
  if (observer.branchId !== assignment.branchId) {
    return {
      ok: false,
      status: 409,
      message: `${observer.name} is not assigned to this campus`,
    };
  }

  // Relies on uq_task (class_assignment_id, observer_id, due_date).
  const [created] = await db
    .insert(observationTasks)
    .values({ classAssignmentId, observerId, dueDate, assignedBy })
    .onConflictDoNothing()
    .returning({ id: observationTasks.id });

  if (!created) {
    return {
      ok: false,
      status: 409,
      message: "That observer is already assigned to this class on that date",
    };
  }

  // Best effort: the assignment stands even if the alert cannot be written.
  try {
    await notifyObservationAssigned({
      taskId: created.id,
      observerId: observer.id,
      observerName: observer.name,
      teacherName: assignment.teacherName,
      subject: assignment.subject,
      gradeLevel: assignment.gradeLevel,
      dueDate,
    });
  } catch (error) {
    console.error("Failed to raise task_assigned notification:", error);
  }

  return {
    ok: true,
    task: {
      id: created.id,
      branchId: assignment.branchId,
      subject: assignment.subject,
      gradeLevel: assignment.gradeLevel,
      academicYear: assignment.academicYear,
      teacherName: assignment.teacherName,
      observerName: observer.name,
      dueDate,
    },
  };
}

/**
 * Hands an existing assignment to a different observer, moves its due date, or
 * both. Whatever is left out keeps its current value.
 *
 * Refused once the write-up has been submitted — that is a record, not work in
 * progress. An unfinished draft is discarded when the observer changes: it
 * belongs to whoever started it, and `uq_observation_task` allows only one per
 * task, so leaving it would hand the new observer a row they cannot touch. The
 * client warns before asking for that.
 */
export async function updateObservationTask(
  taskId: string,
  input: UpdateObservationTaskInput,
): Promise<ObservationTaskResult> {
  const observerId = input.observerId?.trim();
  const dueDate = input.dueDate?.trim();

  if (!observerId && !dueDate) {
    return {
      ok: false,
      status: 400,
      message: "Pick a different observer or a new due date",
    };
  }

  if (observerId && !isUuid(observerId)) {
    return { ok: false, status: 400, message: "observerId must be an id" };
  }

  if (dueDate) {
    if (!isValidDate(dueDate)) {
      return { ok: false, status: 400, message: "dueDate must be a valid YYYY-MM-DD date" };
    }
    if (dueDate < today()) {
      return { ok: false, status: 400, message: "The due date cannot be in the past" };
    }
  }

  const teacher = alias(users, "teacher");

  const [task] = await db
    .select({
      classAssignmentId: observationTasks.classAssignmentId,
      observerId: observationTasks.observerId,
      dueDate: observationTasks.dueDate,
      branchId: classes.branchId,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      teacherName: teacher.name,
      // Present as soon as the observer opens the form, draft or not.
      observationId: observations.id,
      observationStatus: observations.status,
    })
    .from(observationTasks)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observationTasks.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .leftJoin(observations, eq(observations.taskId, observationTasks.id))
    .where(eq(observationTasks.id, taskId))
    .limit(1);

  if (!task) return { ok: false, status: 404, message: "Assignment not found" };

  if (task.observationStatus && task.observationStatus !== "draft") {
    return {
      ok: false,
      status: 409,
      message:
        "This observation has already been submitted, so it can no longer be reassigned",
    };
  }

  const nextObserverId = observerId ?? task.observerId;
  const nextDueDate = dueDate ?? task.dueDate;
  const changingObserver = nextObserverId !== task.observerId;

  const [observer] = await db
    .select({
      id: users.id,
      name: users.name,
      role: users.role,
      branchId: users.branchId,
      isActive: users.isActive,
    })
    .from(users)
    .where(eq(users.id, nextObserverId))
    .limit(1);

  // The incoming observer is vetted; the one already on the task is taken as
  // given, so moving a date does not fail over whoever is holding it.
  if (!observer) return { ok: false, status: 404, message: "Observer not found" };

  if (changingObserver) {
    if (observer.role !== "supervisor" || !observer.isActive) {
      return { ok: false, status: 404, message: "Observer not found" };
    }
    if (observer.branchId !== task.branchId) {
      return {
        ok: false,
        status: 409,
        message: `${observer.name} is not assigned to this campus`,
      };
    }
  }

  // uq_task (class_assignment_id, observer_id, due_date), checked here so the
  // coordinator reads a sentence rather than a constraint violation.
  const [clash] = await db
    .select({ id: observationTasks.id })
    .from(observationTasks)
    .where(
      and(
        eq(observationTasks.classAssignmentId, task.classAssignmentId),
        eq(observationTasks.observerId, nextObserverId),
        eq(observationTasks.dueDate, nextDueDate),
        ne(observationTasks.id, taskId),
      ),
    )
    .limit(1);

  if (clash) {
    return {
      ok: false,
      status: 409,
      message: "That observer is already assigned to this class on that date",
    };
  }

  await db.transaction(async (tx) => {
    // Only a handover discards the draft; moving the date leaves the observer
    // holding the same work with more time to finish it.
    if (task.observationId && changingObserver) {
      await tx
        .delete(notifications)
        .where(eq(notifications.observationId, task.observationId));
      await tx.delete(observations).where(eq(observations.id, task.observationId));
    }

    await tx
      .update(observationTasks)
      .set({ observerId: nextObserverId, dueDate: nextDueDate })
      .where(eq(observationTasks.id, taskId));
  });

  // Only a new observer is told, and only best effort: the reassignment stands
  // either way. A moved date raises nothing, since `task_assigned` is the only
  // type there is and it would announce itself as a new assignment.
  if (changingObserver) {
    try {
      await notifyObservationAssigned({
        taskId,
        observerId: observer.id,
        observerName: observer.name,
        teacherName: task.teacherName,
        subject: task.subject,
        gradeLevel: task.gradeLevel,
        dueDate: nextDueDate,
      });
    } catch (error) {
      console.error("Failed to raise task_assigned notification:", error);
    }
  }

  return {
    ok: true,
    task: {
      id: taskId,
      branchId: task.branchId,
      subject: task.subject,
      gradeLevel: task.gradeLevel,
      academicYear: task.academicYear,
      teacherName: task.teacherName,
      observerName: observer.name,
      dueDate: nextDueDate,
    },
  };
}

/**
 * Cancels an assignment.
 *
 * A submitted write-up is a record and is never destroyed from here. An
 * unfinished draft is: it exists only to answer this assignment, so cancelling
 * the one discards the other — `observations` cascades from `task_id`, and its
 * comments cascade in turn. The dashboard shows both cases as not started, so
 * the client warns about the draft before asking for this.
 *
 * The alerts raised for the assignment go with it. An observer told to observe
 * a class that is no longer on their list is worse than not being told at all.
 */
export async function deleteObservationTask(
  taskId: string,
): Promise<DeleteObservationTaskResult> {
  const [task] = await db
    .select({
      id: observationTasks.id,
      observationId: observations.id,
      status: observations.status,
    })
    .from(observationTasks)
    .leftJoin(observations, eq(observations.taskId, observationTasks.id))
    .where(eq(observationTasks.id, taskId))
    .limit(1);

  if (!task) return { ok: false, status: 404, message: "Assignment not found" };

  if (task.status && task.status !== "draft") {
    return {
      ok: false,
      status: 409,
      message:
        "This observation has already been submitted, so it can no longer be removed",
    };
  }

  await db.transaction(async (tx) => {
    await tx.delete(notifications).where(eq(notifications.taskId, taskId));
    if (task.observationId) {
      await tx
        .delete(notifications)
        .where(eq(notifications.observationId, task.observationId));
    }
    await tx.delete(observationTasks).where(eq(observationTasks.id, taskId));
  });

  return { ok: true };
}
