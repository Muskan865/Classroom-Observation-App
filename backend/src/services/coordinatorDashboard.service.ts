import { and, asc, count, eq, isNull, ne, or } from "drizzle-orm";
import { alias } from "drizzle-orm/pg-core";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";
import type {
  CampusOverview,
  CoordinatorDashboard,
  ObservationCounts,
  ObserverAssignment,
} from "../types/coordinatorDashboard.js";
import {
  isCompleted,
  toObservationStatus,
} from "../types/observationStatus.js";
import { compareGrades, gradeRangeLabel } from "../utils/grade.util.js";

function emptyCounts(): ObservationCounts {
  return { total: 0, completed: 0, pending: 0 };
}

function listBranches() {
  return db
    .select({ id: branches.id, name: branches.name })
    .from(branches)
    .orderBy(asc(branches.name));
}

/** Active staff per branch, split by role. */
function countStaffByBranch() {
  return db
    .select({
      branchId: users.branchId,
      role: users.role,
      total: count(),
    })
    .from(users)
    .where(eq(users.isActive, true))
    .groupBy(users.branchId, users.role);
}

function listGradeLevelsByBranch() {
  return db
    .selectDistinct({
      branchId: classes.branchId,
      gradeLevel: classes.gradeLevel,
    })
    .from(classes);
}

/**
 * Assignments per branch still waiting on a submitted write-up — every one of
 * them pending. A draft counts here rather than below: it is the observer's
 * unfinished work, which the coordinator sees only as an assignment nobody has
 * handed in yet. Counted separately from the observations below so the two
 * halves partition the work rather than overlapping.
 */
function countOutstandingByBranch() {
  return db
    .select({
      branchId: classes.branchId,
      total: count(),
    })
    .from(observationTasks)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observationTasks.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .leftJoin(observations, eq(observations.taskId, observationTasks.id))
    .where(or(isNull(observations.id), eq(observations.status, "draft")))
    .groupBy(classes.branchId);
}

/**
 * Submitted observations per branch, bucketed by status.
 *
 * Reached through `observations.class_assignment_id` rather than the task, so
 * an observation an observer raised on their own initiative counts towards its
 * campus like any other. Counting through `observation_tasks` is what left the
 * campus figures disagreeing with the Observations list.
 *
 * Drafts are left out — nothing a coordinator sees is drawn from one. An
 * assigned draft is still counted, as outstanding work, by the query above.
 */
function countObservationsByBranch() {
  return db
    .select({
      branchId: classes.branchId,
      status: observations.status,
      total: count(),
    })
    .from(observations)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observations.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .where(ne(observations.status, "draft"))
    .groupBy(classes.branchId, observations.status);
}

/**
 * Assignments on active postings that are still outstanding — nothing written
 * up, or a write-up the observer has not submitted.
 *
 * Once the observer submits, the assignment leaves the dashboard: it is no
 * longer work the coordinator has to chase. The submitted write-up itself is
 * read on the Observations screen.
 */
function listOutstandingAssignments() {
  const teacher = alias(users, "teacher");
  const observer = alias(users, "observer");

  return db
    .select({
      id: observationTasks.id,
      branchId: classes.branchId,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      dueDate: observationTasks.dueDate,
      teacherName: teacher.name,
      observerId: observer.id,
      observerName: observer.name,
      // Only a draft survives this query's filter, so its presence is enough.
      draftId: observations.id,
    })
    .from(observationTasks)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observationTasks.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(teacher, eq(teacher.id, classAssignments.teacherId))
    .innerJoin(observer, eq(observer.id, observationTasks.observerId))
    .leftJoin(observations, eq(observations.taskId, observationTasks.id))
    .where(
      and(
        eq(classAssignments.isActive, true),
        or(isNull(observations.id), eq(observations.status, "draft")),
      ),
    )
    .orderBy(asc(observationTasks.dueDate));
}

export async function buildCoordinatorDashboard(): Promise<CoordinatorDashboard> {
  const [
    branchRows,
    staffRows,
    gradeRows,
    outstandingCounts,
    observationCounts,
    outstandingAssignments,
  ] = await Promise.all([
    listBranches(),
    countStaffByBranch(),
    listGradeLevelsByBranch(),
    countOutstandingByBranch(),
    countObservationsByBranch(),
    listOutstandingAssignments(),
  ]);

  const staffByBranch = new Map<string, { teachers: number; observers: number }>();
  const stats = { teachers: 0, observers: 0, observations: 0, pending: 0 };

  for (const row of staffRows) {
    if (row.role === "teacher") stats.teachers += row.total;
    else if (row.role === "supervisor") stats.observers += row.total;

    if (!row.branchId) continue;
    const entry = staffByBranch.get(row.branchId) ?? { teachers: 0, observers: 0 };
    if (row.role === "teacher") entry.teachers += row.total;
    else if (row.role === "supervisor") entry.observers += row.total;
    staffByBranch.set(row.branchId, entry);
  }

  const gradesByBranch = new Map<string, string[]>();
  for (const row of gradeRows) {
    const entry = gradesByBranch.get(row.branchId) ?? [];
    entry.push(row.gradeLevel);
    gradesByBranch.set(row.branchId, entry);
  }

  const countsByBranch = new Map<string, ObservationCounts>();

  /** One place both halves land, so a bucket cannot be updated two ways. */
  function addCount(branchId: string, total: number, done: boolean) {
    const entry = countsByBranch.get(branchId) ?? emptyCounts();
    entry.total += total;
    if (done) entry.completed += total;
    else entry.pending += total;
    countsByBranch.set(branchId, entry);

    stats.observations += total;
    if (!done) stats.pending += total;
  }

  // An assignment nobody has handed in is outstanding work by definition.
  for (const row of outstandingCounts) {
    addCount(row.branchId, row.total, false);
  }

  // Every submitted observation counts towards its campus, assigned or
  // self-initiated, and counts as done.
  for (const row of observationCounts) {
    addCount(
      row.branchId,
      row.total,
      isCompleted(toObservationStatus(row.status)),
    );
  }

  const assignmentsByBranch = new Map<string, ObserverAssignment[]>();

  function addAssignment(branchId: string, entry: ObserverAssignment) {
    const list = assignmentsByBranch.get(branchId) ?? [];
    list.push(entry);
    assignmentsByBranch.set(branchId, list);
  }

  // Reported as not started whether or not a draft exists: from here the only
  // thing that has happened is the assignment itself.
  for (const row of outstandingAssignments) {
    addAssignment(row.branchId, {
      id: row.id,
      observationId: null,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
      academicYear: row.academicYear,
      teacherName: row.teacherName,
      observerId: row.observerId,
      observerName: row.observerName,
      dueDate: row.dueDate,
      hasDraft: row.draftId !== null,
      status: toObservationStatus(null),
    });
  }

  const campuses: CampusOverview[] = branchRows.map((branch) => ({
    id: branch.id,
    name: branch.name,
    gradeRange: gradeRangeLabel(gradesByBranch.get(branch.id) ?? []),
    teachers: staffByBranch.get(branch.id)?.teachers ?? 0,
    observers: staffByBranch.get(branch.id)?.observers ?? 0,
    observations: countsByBranch.get(branch.id) ?? emptyCounts(),
    assignments: (assignmentsByBranch.get(branch.id) ?? []).sort(
      (a, b) =>
        compareGrades(a.gradeLevel, b.gradeLevel) ||
        a.subject.localeCompare(b.subject),
    ),
  }));

  return { stats, campuses };
}
