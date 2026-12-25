
import type { ObservationStatus } from "./observationStatus.js";

export interface TeacherStats {
  total: number;
  pending: number;
  reviewed: number;
}

export interface TeacherObservation {
  /** `observation_tasks.id`, or null when the observer wrote this without a
   *  formal assignment. Identify the row by [observationId], which is always
   *  present — this is context, not a key. */
  id: string | null;
  observationId: string;
  classAssignmentId: string;
  observerName: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  observationDate: string;
  status: ObservationStatus;
}

export interface ObservationComment {
  id: string;
  authorId: string;
  authorName: string;
  authorRole: "coordinator" | "supervisor" | "teacher";
  /** ISO timestamp. */
  createdAt: string;
  content: string;
}

export interface TeacherObservationListItem extends TeacherObservation {
  strengthsPreview: string | null;
  actionItemsPreview: string | null;
  /** The most recent entry in the chain, or null while nobody has replied. */
  latestComment: ObservationComment | null;
}

export interface TeacherObservationDetail extends TeacherObservation {
  teacherName: string;
  campusName: string;
  strengths: string | null;
  areasForImprovement: string | null;
  actionItems: string | null;
  overallSummary: string | null;
  acknowledgedAt: string | null;
  comments: ObservationComment[];
}
export interface TeacherSubject {
  /** `class_assignments.id`. */
  id: string;
  subject: string;
  gradeLevel: string;
  academicYear: string;
  observations: number;
  lastObservationDate: string | null;
}

export interface TeacherDashboard {
  campusName: string | null;
  gradeRange: string | null;
  stats: TeacherStats;
  pendingReview: TeacherObservation[];
  subjects: TeacherSubject[];
}
