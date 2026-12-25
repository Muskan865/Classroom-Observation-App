
import type { ObservationStatus } from "./observationStatus.js";

/**
 * An observer is measured on the work assigned to them, not on write-ups that
 * happen to exist — so unlike the teacher's figures, a task with no
 * `observations` row yet is still counted here. It is the observer's whole
 * backlog.
 */
export interface ObserverStats {
  /** Assignments nobody has started, plus every observation written —
   *  whether it answered an assignment or the observer raised it themselves. */
  total: number;
  /** Still the observer's to write: `not_started` or `draft`. */
  pending: number;
  /**
   * `submitted` or `acknowledged` — the observer has done their part, whether
   * or not the teacher has acknowledged it yet. This is the shared rule from
   * `isCompleted` in `types/observationStatus.ts`, so the observer's figures
   * agree with the coordinator's.
   */
  completed: number;
}

/**
 * One row on the dashboard.
 *
 * Either an assignment nobody has written up yet, or an observation — which
 * may or may not have answered an assignment. [id] and [observationId] are
 * therefore never both null, and never necessarily both set.
 */
export interface ObserverTask {
  /** `observation_tasks.id`, or null for a self-initiated observation. */
  id: string | null;
  /**
   * `class_assignments.id` — the teacher's posting this task observes.
   *
   * Several tasks can share one posting (a class observed more than once), so
   * this is what the per-class history is keyed on, not [id].
   */
  classAssignmentId: string;
  /** `observations.id`, or null while the task has no write-up yet. */
  observationId: string | null;
  teacherName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  /** The assignment's deadline; null for a self-initiated observation. */
  dueDate: string | null;
  /** The coordinator who raised the assignment. Null when self-initiated, and
   *  also for assignments made before the column existed. */
  assignedByName: string | null;
  /** Null until the observation exists. */
  observationDate: string | null;
  /** True when the observer raised this themselves, with no assignment. */
  selfInitiated: boolean;
  /** The date to show: when the observation happened, else when it is due. */
  date: string;
  status: ObservationStatus;
}

/** One section on the dashboard — every task this observer holds in a grade. */
export interface ObserverGradeGroup {
  gradeLevel: string;
  total: number;
  pending: number;
  completed: number;
  /** The tasks themselves, newest first. */
  tasks: ObserverTask[];
}

/**
 * One class on the observer's campus, whether or not anything has been
 * assigned or written for it.
 *
 * This is the roster the home screen lists — every grade, and every subject
 * under it. It is deliberately not part of [ObserverDashboard.gradeGroups]:
 * a class nobody has been asked to observe is not outstanding work, so it must
 * not reach [ObserverStats] or [ObserverDashboard.actionRequired].
 */
export interface ObserverCampusClass {
  /** `class_assignments.id`. */
  classAssignmentId: string;
  teacherName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  /**
   * Observations written for this class by anyone on the campus, excluding
   * colleagues' unsubmitted drafts.
   *
   * Campus-wide on purpose, unlike everything under
   * [ObserverDashboard.gradeGroups], which stays scoped to the caller.
   */
  totalObservations: number;
  /** An assignment on this class with nothing written yet, when there is one —
   *  so the roster can start from it rather than beside it. */
  openTaskId: string | null;
  /** That assignment's deadline. */
  openTaskDueDate: string | null;
}

export interface ObserverDashboard {
  campusName: string | null;
  /** "PG – Grade 3" across the campus's classes. */
  gradeRange: string | null;
  stats: ObserverStats;
  /**
   * The observer's own queue, newest first: tasks they still have to write up.
   * The list form of `stats.pending`, so the count and the list can never
   * disagree. Named for what it asks of the observer — a `submitted` task is
   * waiting on the teacher, not on them, and so is not here.
   */
  actionRequired: ObserverTask[];
  /**
   * Work only — grades where something has been assigned or written. Use
   * [campusClasses] for the full roster the home screen lists.
   */
  gradeGroups: ObserverGradeGroup[];
  /** The whole campus roster, ordered by grade then subject. */
  campusClasses: ObserverCampusClass[];
}
