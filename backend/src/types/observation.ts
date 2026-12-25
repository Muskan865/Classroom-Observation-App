
import type { ObservationStatus } from "./observationStatus.js";
import type { ObservationComment } from "./teacherDashboard.js";

// One shape for a comment, wherever it is read from. Defined on the teacher
// side first; re-exported here so observer modules do not have to reach into
// another role's types to name it.
export type { ObservationComment };

/** The four free-text sections of a write-up. Each is null until written. */
export interface ObservationWriteUp {
  strengths: string | null;
  areasForImprovement: string | null;
  actionItems: string | null;
  overallSummary: string | null;
}

/**
 * A write-up edit. Every field is optional and absence means "leave alone" —
 * which is what lets Save Draft send only what changed. An explicit null
 * clears a section, so it is distinct from omitting the key.
 */
export type ObservationWriteUpInput = Partial<ObservationWriteUp>;

/**
 * Starting a write-up, optionally with its first content.
 *
 * The write-up fields are carried here so the app can defer creating the row
 * until the observer actually saves something — one call that creates and
 * fills, rather than an empty row followed by an update.
 */
export interface CreateObservationInput extends ObservationWriteUpInput {
  /** The assignment being answered. Omit for a self-initiated observation. */
  taskId?: string;
  /** Required when there is no [taskId] — which class is being observed. */
  classAssignmentId?: string;
  /** ISO date, `YYYY-MM-DD`. Defaults to today when omitted. */
  observationDate?: string;
}

/** A class this observer may write a self-initiated observation against. */
export interface ObservableClass {
  /** `class_assignments.id`. */
  id: string;
  teacherName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  /** An open task for this class, when one exists — starting from it keeps
   *  the assignment and the write-up joined up rather than leaving the task
   *  looking untouched beside a self-initiated observation. */
  openTaskId: string | null;
  /** The open task's deadline, when there is one. */
  dueDate: string | null;
}

/**
 * One observation with the context the write-up screen needs around it: which
 * teacher, which class, and the dates that bound the task.
 */
export interface ObservationDetail extends ObservationWriteUp {
  /** `observations.id`. */
  id: string;
  /** `observation_tasks.id`, or null when the observer started this one
   *  themselves rather than answering an assignment. */
  taskId: string | null;
  /** `class_assignments.id` — set either way. */
  classAssignmentId: string;
  status: ObservationStatus;
  /** ISO date, `YYYY-MM-DD`. */
  observationDate: string;
  /** The task's deadline; null for a self-initiated observation, which has
   *  no assignment and therefore no due date. */
  dueDate: string | null;
  /** The coordinator who raised the assignment. Null for a self-initiated
   *  observation, and also for assignments made before the column existed. */
  assignedByName: string | null;
  /** Who wrote it — an observation may belong to a colleague on the campus. */
  observerName: string;
  /** False when a colleague wrote it. Reading is campus-wide once submitted,
   *  but editing, submitting and deleting stay with the author. */
  isOwn: boolean;
  teacherName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  campusName: string;
  /** ISO timestamps, each null until that step happens. */
  startedAt: string | null;
  submittedAt: string | null;
  acknowledgedAt: string | null;
  /**
   * The chain, oldest first. Always empty while the observation is a draft —
   * a teacher cannot see it yet, so nobody can have replied.
   */
  comments: ObservationComment[];
}

/** One entry in a class's observation history. */
export interface ObserverClassObservation {
  /** `observations.id`. */
  id: string;
  /** `observation_tasks.id`, or null when self-initiated. */
  taskId: string | null;
  status: ObservationStatus;
  /** ISO date, `YYYY-MM-DD`. */
  observationDate: string;
  /** Null for a self-initiated observation. */
  dueDate: string | null;
  /** The coordinator who raised the assignment, when there was one. */
  assignedByName: string | null;
  /** Who wrote it — a class's history spans every observer on the campus. */
  observerName: string;
  /** False when a colleague wrote it, which is what hides the write controls. */
  isOwn: boolean;
  /** ISO timestamps, null until that step happens. */
  submittedAt: string | null;
  acknowledgedAt: string | null;
  strengths: string | null;
  areasForImprovement: string | null;
  actionItems: string | null;
  overallSummary: string | null;
  /** So a list row can say "2 replies" without fetching every chain. */
  commentCount: number;
}

/**
 * Every observation this observer has written for one class posting, newest
 * first, with the class context the history header needs.
 */
export interface ObserverClassHistory {
  /** `class_assignments.id`. */
  classAssignmentId: string;
  teacherName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  campusName: string;
  observations: ObserverClassObservation[];
}
