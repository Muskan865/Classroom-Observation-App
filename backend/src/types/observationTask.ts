
import type { ObservationStatus } from "./observationStatus.js";

export interface AssignmentOptionClass {
  /** `class_assignments.id` — the teacher's posting to a class. */
  id: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  teacherName: string;
}

export interface AssignmentOptionObserver {
  id: string;
  name: string;
}

export interface CampusAssignmentOptions {
  id: string;
  name: string;
  observers: AssignmentOptionObserver[];
  classAssignments: AssignmentOptionClass[];
}

export interface AssignmentOptions {
  campuses: CampusAssignmentOptions[];
}

export interface CreateObservationTaskInput {
  classAssignmentId: string;
  observerId: string;
  /** ISO date, `YYYY-MM-DD`. */
  dueDate: string;
}

/** Both are optional: a reassignment may move the observer, the due date or
 *  both, and whatever is left out keeps its current value. */
export interface UpdateObservationTaskInput {
  observerId?: string;
  /** ISO date, `YYYY-MM-DD`. */
  dueDate?: string;
}

export interface CreatedObservationTask {
  id: string;
  branchId: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  teacherName: string;
  observerName: string;
  dueDate: string;
}

/** Services return failures as data so controllers own the HTTP mapping.
 *  Shared by creating an assignment and reassigning one. */
export type ObservationTaskResult =
  | { ok: true; task: CreatedObservationTask }
  | { ok: false; status: number; message: string };

/** Nothing to hand back on a removal beyond whether it happened. */
export type DeleteObservationTaskResult =
  | { ok: true }
  | { ok: false; status: number; message: string };

export interface ObservationListItem {
  /** `observation_tasks.id`, or null when the observer raised the observation
   *  themselves. Never null at the same time as [observationId]. */
  id: string | null;
  observationId: string | null;
  teacherName: string;
  observerName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  branchId: string;
  branchName: string;
  /** Null for a self-initiated observation, which answers no assignment. */
  dueDate: string | null;
  observationDate: string | null;
  /** The date to show: when the observation happened, else when it is due. */
  date: string;
  status: ObservationStatus;
}

export interface ObservationListFilters {
  search?: string;
  branchId?: string;
  status?: ObservationStatus;
}
