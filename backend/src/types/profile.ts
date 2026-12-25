
import type { UserRole } from "./userManagement.js";

export interface UserProfile {
  id: string;
  name: string;
  email: string;
  phone: string | null;
  role: UserRole;
  branchId: string | null;
  /** Null for coordinators, who are not bound to a campus. */
  branchName: string | null;
  profilePicture: string | null;
}

/** Deliberately no password: only a coordinator can set one. */
export interface UpdateProfileInput {
  name?: string;
  email?: string;
  phone?: string | null;
}
