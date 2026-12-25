import { and, asc, desc, eq, inArray } from "drizzle-orm";
import { alias } from "drizzle-orm/pg-core";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { observationComments } from "../db/schema/comments.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";
import type { ObservationStatus } from "../types/observationStatus.js";
import { toObservationStatus } from "../types/observationStatus.js";
import type { ServiceResult } from "../types/serviceResult.js";
import type {
  ObservationComment,
  TeacherDashboard,
  TeacherObservation,
  TeacherObservationDetail,
  TeacherObservationListItem,
  TeacherSubject,
} from "../types/teacherDashboard.js";
import {
  notifyCommentAdded,
  notifyObservationAcknowledged,
} from "./notification.service.js";
import { compareGrades, gradeRangeLabel } from "../utils/grade.util.js";

/** The only statuses a teacher is shown: an observation the observer is still
 *  drafting — or has not begun — is not theirs to see yet. */
const SHARED_STATUSES = ["submitted", "acknowledged"] as const;

export type TeacherVisibleStatus = (typeof SHARED_STATUSES)[number];

export function isTeacherVisibleStatus(
  value: string,
): value is TeacherVisibleStatus {
  return (SHARED_STATUSES as readonly string[]).includes(value);
}

function findCampus(teacherId: string) {
  return db
    .select({ id: branches.id, name: branches.name })
    .from(users)
    .innerJoin(branches, eq(branches.id, users.branchId))
    .where(eq(users.id, teacherId))
    .limit(1);
}

function listCampusGradeLevels(branchId: string) {
  return db
    .selectDistinct({ gradeLevel: classes.gradeLevel })
    .from(classes)
    .where(eq(classes.branchId, branchId));
}

/** The classes this teacher currently holds. */
function listTeachingPosts(teacherId: string) {
  return db
    .select({
      id: classAssignments.id,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
    })
    .from(classAssignments)
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .where(
      and(
        eq(classAssignments.teacherId, teacherId),
        eq(classAssignments.isActive, true),
      ),
    );
}

export interface TeacherObservationFilters {
  status?: TeacherVisibleStatus | undefined;
  /** `class_assignments.id`, for the observations of a single posting. */
  classAssignmentId?: string | undefined;
}

function listSharedObservations(
  teacherId: string,
  filters: TeacherObservationFilters = {},
) {
  const { status, classAssignmentId } = filters;

  return db
    .select({
      id: observations.taskId,
      classAssignmentId: classAssignments.id,
      observationId: observations.id,
      observerName: users.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      observationDate: observations.observationDate,
      status: observations.status,
      strengths: observations.strengths,
      actionItems: observations.actionItems,
    })
    .from(observations)
    // Reached through the class rather than the task: an observation the
    // observer started themselves has no task, and joining through one would
    // hide exactly those from the teacher they were written for.
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observations.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(users, eq(users.id, observations.observerId))
    .where(
      and(
        eq(classAssignments.teacherId, teacherId),
        classAssignmentId
          ? eq(classAssignments.id, classAssignmentId)
          : undefined,
        status
          ? eq(observations.status, status)
          : inArray(observations.status, [...SHARED_STATUSES]),
      ),
    )
    .orderBy(desc(observations.observationDate));
}

function toObservation(row: {
  id: string | null;
  observationId: string;
  classAssignmentId: string;
  observerName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  observationDate: string;
  status: string | null;
}): TeacherObservation {
  return {
    id: row.id,
    observationId: row.observationId,
    classAssignmentId: row.classAssignmentId,
    observerName: row.observerName,
    subject: row.subject,
    gradeLevel: row.gradeLevel,
    academicYear: row.academicYear,
    observationDate: row.observationDate,
    status: toObservationStatus(row.status),
  };
}

const PREVIEW_LENGTH = 180;

function toPreview(value: string | null): string | null {
  const text = value?.trim();
  if (!text) return null;
  if (text.length <= PREVIEW_LENGTH) return text;

  const cut = text.slice(0, PREVIEW_LENGTH);
  const lastSpace = cut.lastIndexOf(" ");
  // A field with no space in its first 180 characters is cut mid-word rather
  // than collapsed to nothing.
  const kept = lastSpace > 0 ? cut.slice(0, lastSpace) : cut;
  return `${kept.trimEnd()}…`;
}

function findOwnedObservation(teacherId: string, observationId: string) {
  const teacher = alias(users, "teacher");

  return db
    .select({
      id: observations.taskId,
      observationId: observations.id,
      classAssignmentId: classAssignments.id,
      observerName: users.name,
      teacherName: teacher.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      observationDate: observations.observationDate,
      status: observations.status,
      strengths: observations.strengths,
      areasForImprovement: observations.areasForImprovement,
      actionItems: observations.actionItems,
      overallSummary: observations.overallSummary,
      acknowledgedAt: observations.acknowledgedAt,
      observerId: observations.observerId,
      campusName: branches.name,
    })
    .from(observations)
    // Through the class, not the task — see `listSharedObservations`.
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observations.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(branches, eq(branches.id, classes.branchId))
    .innerJoin(users, eq(users.id, observations.observerId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .where(
      and(
        eq(observations.id, observationId),
        eq(classAssignments.teacherId, teacherId),
        inArray(observations.status, [...SHARED_STATUSES]),
      ),
    )
    .limit(1);
}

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

export async function getTeacherObservationDetail(
  teacherId: string,
  observationId: string,
): Promise<ServiceResult<TeacherObservationDetail>> {
  const [row] = await findOwnedObservation(teacherId, observationId);
  if (!row) return { ok: false, status: 404, message: "Observation not found" };

  const comments = await listComments(observationId);

  return {
    ok: true,
    data: {
      ...toObservation(row),
      teacherName: row.teacherName,
      campusName: row.campusName,
      strengths: row.strengths,
      areasForImprovement: row.areasForImprovement,
      actionItems: row.actionItems,
      overallSummary: row.overallSummary,
      acknowledgedAt: row.acknowledgedAt?.toISOString() ?? null,
      comments: comments.map(toComment),
    },
  };
}

const MAX_COMMENT = 2000;

function readComment(content: string | undefined): ServiceResult<string> {
  const trimmed = content?.trim() ?? "";
  if (trimmed === "") {
    return { ok: false, status: 400, message: "content is required" };
  }
  if (trimmed.length > MAX_COMMENT) {
    return {
      ok: false,
      status: 400,
      message: `content must be ${MAX_COMMENT} characters or fewer`,
    };
  }
  return { ok: true, data: trimmed };
}

export async function addTeacherComment(
  teacherId: string,
  observationId: string,
  content: string | undefined,
): Promise<ServiceResult<ObservationComment>> {
  const parsed = readComment(content);
  if (!parsed.ok) return parsed;

  const [row] = await findOwnedObservation(teacherId, observationId);
  if (!row) return { ok: false, status: 404, message: "Observation not found" };

  const [created] = await db
    .insert(observationComments)
    .values({ observationId, authorId: teacherId, content: parsed.data })
    .returning({
      id: observationComments.id,
      createdAt: observationComments.createdAt,
    });

  if (!created) {
    return { ok: false, status: 500, message: "Failed to save the comment" };
  }

  try {
    await notifyCommentAdded({
      observationId,
      taskId: row.id,
      recipientId: row.observerId,
      authorName: row.teacherName,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
    });
  } catch (error) {
    console.error("Failed to raise comment_added notification:", error);
  }

  return {
    ok: true,
    data: {
      id: created.id,
      authorId: teacherId,
      authorName: row.teacherName,
      authorRole: "teacher",
      createdAt: created.createdAt.toISOString(),
      content: parsed.data,
    },
  };
}

export async function acknowledgeObservation(
  teacherId: string,
  observationId: string,
  response: string | undefined,
): Promise<ServiceResult<TeacherObservationDetail>> {
  const hasResponse = (response?.trim() ?? "") !== "";
  const parsed = hasResponse ? readComment(response) : null;
  if (parsed && !parsed.ok) return parsed;

  const [row] = await findOwnedObservation(teacherId, observationId);
  if (!row) return { ok: false, status: 404, message: "Observation not found" };

  if (row.status === "acknowledged") {
    return {
      ok: false,
      status: 409,
      message: "You have already acknowledged this observation",
    };
  }

  await db.transaction(async (tx) => {
    if (parsed?.ok) {
      await tx.insert(observationComments).values({
        observationId,
        authorId: teacherId,
        content: parsed.data,
      });
    }

    await tx
      .update(observations)
      .set({ status: "acknowledged", acknowledgedAt: new Date() })
      .where(eq(observations.id, observationId));
  });

  try {
    await notifyObservationAcknowledged({
      observationId,
      taskId: row.id,
      observerId: row.observerId,
      teacherName: row.teacherName,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
    });
  } catch (error) {
    console.error("Failed to raise observation_acknowledged notification:", error);
  }

  return getTeacherObservationDetail(teacherId, observationId);
}

async function findLatestComments(
  observationIds: string[],
): Promise<Map<string, ObservationComment>> {
  const latest = new Map<string, ObservationComment>();
  // `inArray` on an empty list is not worth a round trip.
  if (observationIds.length === 0) return latest;

  const rows = await db
    .select({
      id: observationComments.id,
      observationId: observationComments.observationId,
      authorId: observationComments.authorId,
      authorName: users.name,
      authorRole: users.role,
      createdAt: observationComments.createdAt,
      content: observationComments.content,
    })
    .from(observationComments)
    .innerJoin(users, eq(users.id, observationComments.authorId))
    .where(inArray(observationComments.observationId, observationIds))
    .orderBy(asc(observationComments.createdAt));

  for (const row of rows) latest.set(row.observationId, toComment(row));
  return latest;
}

export async function listTeacherObservations(
  teacherId: string,
  filters: TeacherObservationFilters = {},
): Promise<TeacherObservationListItem[]> {
  const rows = await listSharedObservations(teacherId, filters);
  const comments = await findLatestComments(
    rows.map((row) => row.observationId),
  );

  return rows.map((row) => ({
    ...toObservation(row),
    strengthsPreview: toPreview(row.strengths),
    actionItemsPreview: toPreview(row.actionItems),
    latestComment: comments.get(row.observationId) ?? null,
  }));
}

export async function buildTeacherDashboard(
  teacherId: string,
): Promise<TeacherDashboard> {
  const [campus] = await findCampus(teacherId);

  const [gradeRows, postRows, observationRows] = await Promise.all([
    campus ? listCampusGradeLevels(campus.id) : [],
    listTeachingPosts(teacherId),
    listSharedObservations(teacherId),
  ]);

  const stats = { total: 0, pending: 0, reviewed: 0 };
  const pendingReview: TeacherObservation[] = [];
  const countByPost = new Map<string, { total: number; latest: string }>();

  for (const row of observationRows) {
    const status: ObservationStatus = toObservationStatus(row.status);

    stats.total += 1;
    if (status === "acknowledged") stats.reviewed += 1;
    else {
      stats.pending += 1;
      pendingReview.push(toObservation(row));
    }

    const entry = countByPost.get(row.classAssignmentId);
    if (entry) entry.total += 1;
    else {
      countByPost.set(row.classAssignmentId, {
        total: 1,
        latest: row.observationDate,
      });
    }
  }

  const subjects: TeacherSubject[] = postRows
    .map((post) => ({
      id: post.id,
      subject: post.subject,
      gradeLevel: post.gradeLevel,
      academicYear: post.academicYear,
      observations: countByPost.get(post.id)?.total ?? 0,
      lastObservationDate: countByPost.get(post.id)?.latest ?? null,
    }))
    .sort(
      (a, b) =>
        compareGrades(a.gradeLevel, b.gradeLevel) ||
        a.subject.localeCompare(b.subject),
    );

  return {
    campusName: campus?.name ?? null,
    gradeRange: gradeRangeLabel(gradeRows.map((row) => row.gradeLevel)),
    stats,
    pendingReview,
    subjects,
  };
}
