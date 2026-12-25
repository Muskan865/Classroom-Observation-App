
import type { ObservationStatus } from "./observationStatus.js";

export interface ObservationCounts {
  total: number;
  completed: number;
  pending: number;
}

/** One row under a campus: an assignment nobody has written up, or an
 *  observation — which may have answered an assignment or been raised by the
 *  observer alone. [id] and [observationId] are never both null. */
export interface ObserverAssignment {
  /** `observation_tasks.id`, or null when self-initiated. */
  id: string | null;
  /** `observations.id`, or null while nothing has been written. */
  observationId: string | null;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  teacherName: string;
  observerId: string;
  observerName: string;
  /** Null for a self-initiated observation, which answers no assignment. */
  dueDate: string | null;
  /** The observer has an unfinished write-up. Reported as a flag, not a
   *  status: the coordinator never sees a draft, but has to be warned before
   *  cancelling or handing over an assignment that would discard one. */
  hasDraft: boolean;
  status: ObservationStatus;
}

export interface CampusOverview {
  id: string;
  name: string;
  gradeRange: string | null;
  teachers: number;
  observers: number;
  observations: ObservationCounts;
  assignments: ObserverAssignment[];
}

export interface CoordinatorStats {
  teachers: number;
  observers: number;
  observations: number;
  pending: number;
}

export interface CoordinatorDashboard {
  stats: CoordinatorStats;
  campuses: CampusOverview[];
}
