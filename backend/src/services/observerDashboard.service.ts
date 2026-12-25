import { and, count, eq, inArray, isNull, or } from "drizzle-orm";
import { alias } from "drizzle-orm/pg-core";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";
import { isCompleted, toObservationStatus } from "../types/observationStatus.js";
import type {
  ObserverCampusClass,
  ObserverDashboard,
  ObserverGradeGroup,
  ObserverTask,
} from "../types/observerDashboard.js";
import { compareGrades, gradeRangeLabel } from "../utils/grade.util.js";

function findCampus(observerId: string) {
  return db
    .select({ id: branches.id, name: branches.name })
    .from(users)
    .innerJoin(branches, eq(branches.id, users.branchId))
    .where(eq(users.id, observerId))
    .limit(1);
}

function listCampusGradeLevels(branchId: string) {
  return db
    .selectDistinct({ gradeLevel: classes.gradeLevel })
    .from(classes)
    .where(eq(classes.branchId, branchId));
}

/**
 * Every class on the campus a teacher currently holds — the observer's roster,
 * independent of whether any of it has been assigned or observed.
 *
 * Kept separate from the work queries below rather than folded into them: the
 * home screen lists the whole campus, but a class nobody has been asked to
 * observe is not outstanding work and must stay out of the figures.
 *
 * `openTaskId` is an assignment on the class with nothing written yet, so
 * starting from the roster can answer that assignment instead of raising a
 * second, unconnected observation beside it.
 */
function listCampusClasses(branchId: string, observerId: string) {
  const teacher = alias(users, "teacher");

  return db
    .select({
      classAssignmentId: classAssignments.id,
      teacherName: teacher.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      openTaskId: observationTasks.id,
      openTaskDueDate: observationTasks.dueDate,
      startedObservationId: observations.id,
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
        eq(classes.branchId, branchId),
        eq(classAssignments.isActive, true),
      ),
    );
}

/**
 * Observations per class on the campus, counted across every observer.
 *
 * Deliberately its own query rather than folded into the work queries below:
 * those stay scoped to the caller and feed the stats and grade groups, which
 * must keep meaning "my work". This one is campus-wide and feeds only the
 * subject card's total.
 *
 * A colleague's draft is excluded — it is private to its author until
 * submitted, so it must not show up in anyone else's count either.
 */
function countObservationsByClass(branchId: string, observerId: string) {
  return db
    .select({
      classAssignmentId: observations.classAssignmentId,
      total: count(),
    })
    .from(observations)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observations.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .where(
      and(
        eq(classes.branchId, branchId),
        or(
          eq(observations.observerId, observerId),
          inArray(observations.status, ["submitted", "acknowledged"]),
        ),
      ),
    )
    .groupBy(observations.classAssignmentId);
}

/**
 * Assignments nobody has written up yet.
 *
 * The `leftJoin` plus `isNull` is what selects them: a task with an
 * observation is represented by that observation instead, in the query below,
 * so the two halves partition the work rather than overlapping. Deleting an
 * observation moves its task back into this half automatically, which is what
 * makes a deleted write-up read as `not_started` again with no extra step.
 */
function listUnstartedTasks(observerId: string) {
  const assigner = alias(users, "assigner");

  return db
    .select({
      id: observationTasks.id,
      classAssignmentId: classAssignments.id,
      teacherName: users.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      dueDate: observationTasks.dueDate,
      assignedByName: assigner.name,
    })
    .from(observationTasks)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observationTasks.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(users, eq(users.id, classAssignments.teacherId))
    .leftJoin(assigner, eq(assigner.id, observationTasks.assignedBy))
    .leftJoin(observations, eq(observations.taskId, observationTasks.id))
    .where(
      and(eq(observationTasks.observerId, observerId), isNull(observations.id)),
    );
}

/**
 * Every observation this observer has written, assigned or not.
 *
 * Scoped on `observations.observer_id` and reached through the class, so a
 * self-initiated row — which has no task at all — counts the same as one that
 * answered an assignment. The task is joined only for its due date.
 */
function listWrittenObservations(observerId: string) {
  const assigner = alias(users, "assigner");

  return db
    .select({
      id: observations.taskId,
      classAssignmentId: classAssignments.id,
      observationId: observations.id,
      teacherName: users.name,
      subject: classes.subject,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      dueDate: observationTasks.dueDate,
      assignedByName: assigner.name,
      observationDate: observations.observationDate,
      status: observations.status,
    })
    .from(observations)
    .innerJoin(
      classAssignments,
      eq(classAssignments.id, observations.classAssignmentId),
    )
    .innerJoin(classes, eq(classes.id, classAssignments.classId))
    .innerJoin(users, eq(users.id, classAssignments.teacherId))
    .leftJoin(observationTasks, eq(observationTasks.id, observations.taskId))
    .leftJoin(assigner, eq(assigner.id, observationTasks.assignedBy))
    .where(eq(observations.observerId, observerId));
}

export async function buildObserverDashboard(
  observerId: string,
): Promise<ObserverDashboard> {
  // An observer always has a branch (chk_branch_required), but the row is read
  // through a join, so treat a missing campus as "no campus" rather than fail.
  const [campus] = await findCampus(observerId);

  const [gradeRows, rosterRows, observationCounts, unstarted, written] =
    await Promise.all([
      campus ? listCampusGradeLevels(campus.id) : [],
      campus ? listCampusClasses(campus.id, observerId) : [],
      campus ? countObservationsByClass(campus.id, observerId) : [],
      listUnstartedTasks(observerId),
      listWrittenObservations(observerId),
    ]);

  // The two halves are disjoint by construction, so this is a concatenation
  // rather than a merge — nothing can be counted twice.
  const rows: ObserverTask[] = [
    ...unstarted.map((row) => ({
      id: row.id,
      classAssignmentId: row.classAssignmentId,
      observationId: null,
      teacherName: row.teacherName,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
      academicYear: row.academicYear,
      dueDate: row.dueDate,
      assignedByName: row.assignedByName,
      observationDate: null,
      // Nothing has happened yet, so the deadline is the only date to sort on.
      date: row.dueDate,
      selfInitiated: false,
      status: toObservationStatus(null),
    })),
    ...written.map((row) => ({
      id: row.id,
      classAssignmentId: row.classAssignmentId,
      observationId: row.observationId,
      teacherName: row.teacherName,
      subject: row.subject,
      gradeLevel: row.gradeLevel,
      academicYear: row.academicYear,
      dueDate: row.dueDate,
      assignedByName: row.assignedByName,
      observationDate: row.observationDate,
      date: row.observationDate,
      selfInitiated: row.id === null,
      status: toObservationStatus(row.status),
    })),
  ].sort((a, b) => b.date.localeCompare(a.date));

  const stats = { total: 0, pending: 0, completed: 0 };
  const actionRequired: ObserverTask[] = [];

  // Bucketed by grade. The rows are already newest first and are appended in
  // order, so each bucket keeps that ordering for free.
  const tasksByGrade = new Map<string, ObserverTask[]>();

  for (const task of rows) {
    stats.total += 1;
    if (isCompleted(task.status)) stats.completed += 1;
    else {
      stats.pending += 1;
      actionRequired.push(task);
    }

    const bucket = tasksByGrade.get(task.gradeLevel) ?? [];
    bucket.push(task);
    tasksByGrade.set(task.gradeLevel, bucket);
  }

  const gradeGroups: ObserverGradeGroup[] = [...tasksByGrade.entries()]
    .map(([gradeLevel, tasks]) => {
      const completed = tasks.filter((task) => isCompleted(task.status)).length;
      return {
        gradeLevel,
        total: tasks.length,
        pending: tasks.length - completed,
        completed,
        tasks,
      };
    })
    .sort((a, b) => compareGrades(a.gradeLevel, b.gradeLevel));

  // One entry per class. The left joins repeat a class that carries several
  // tasks, so the first assignment still awaiting a write-up wins.
  const roster = new Map<string, ObserverCampusClass>();

  const totalByClass = new Map(
    observationCounts.map((row) => [row.classAssignmentId, row.total]),
  );

  for (const row of rosterRows) {
    const open = row.startedObservationId === null ? row.openTaskId : null;
    const existing = roster.get(row.classAssignmentId);

    if (!existing) {
      roster.set(row.classAssignmentId, {
        classAssignmentId: row.classAssignmentId,
        teacherName: row.teacherName,
        subject: row.subject,
        gradeLevel: row.gradeLevel,
        academicYear: row.academicYear,
        openTaskId: open,
        openTaskDueDate: open ? row.openTaskDueDate : null,
        totalObservations: totalByClass.get(row.classAssignmentId) ?? 0,
      });
    } else if (existing.openTaskId === null && open !== null) {
      existing.openTaskId = open;
      existing.openTaskDueDate = row.openTaskDueDate;
    }
  }

  const campusClasses = [...roster.values()].sort(
    (a, b) =>
      compareGrades(a.gradeLevel, b.gradeLevel) ||
      a.subject.localeCompare(b.subject),
  );

  return {
    campusName: campus?.name ?? null,
    gradeRange: gradeRangeLabel(gradeRows.map((row) => row.gradeLevel)),
    stats,
    actionRequired,
    gradeGroups,
    campusClasses,
  };
}
