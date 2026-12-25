export type UserRole = "coordinator" | "supervisor" | "teacher";

export interface ManagedUser {
  id: string;
  name: string;
  email: string;
  phone: string | null;
  role: UserRole;
  branchId: string | null;
  branchName: string | null;
  isActive: boolean;
  classes: string[];
  observationCount: number;
}

export interface CreateUserInput {
  name: string;
  email: string;
  password: string;
  phone?: string | null;
  role: UserRole;
  branchId?: string | null;
  /** `classes.id` values. Required for a teacher — a teacher with no classes
   *  cannot be observed, so the role is not allowed to exist that way. */
  classIds?: string[];
}

export interface UpdateUserInput {
  name?: string;
  email?: string;
  password?: string;
  phone?: string | null;
  role?: UserRole;
  branchId?: string | null;
  isActive?: boolean;
  /** Replaces the teacher's classes. Required when a teacher's campus changes,
   *  since their existing classes belong to the campus they are leaving. */
  classIds?: string[];
}

/** One class at a teacher's campus, flagged with whether they hold it. Both
 *  halves travel together because the assignment screen needs both. */
export interface TeacherClassOption {
  /** `classes.id` — what the client sends back to assign or drop it. */
  id: string;
  gradeLevel: string;
  academicYear: string;
  subject: string;
  assigned: boolean;
}

export interface DeleteUserOutcome {
  removed: boolean;
  message: string;
}

export type { ServiceResult } from "./serviceResult.js";
