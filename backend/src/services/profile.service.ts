import { eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { users } from "../db/schema/users.schema.js";
import type { UpdateProfileInput, UserProfile } from "../types/profile.js";
import type { ServiceResult } from "../types/serviceResult.js";
import { updateUser } from "./userManagement.service.js";

export async function getProfile(userId: string): Promise<UserProfile | null> {
  const [profile] = await db
    .select({
      id: users.id,
      name: users.name,
      email: users.email,
      phone: users.phone,
      role: users.role,
      branchId: users.branchId,
      branchName: branches.name,
      profilePicture: users.profilePicture,
    })
    .from(users)
    .leftJoin(branches, eq(branches.id, users.branchId))
    .where(eq(users.id, userId))
    .limit(1);

  return profile ?? null;
}

/**
 * A user editing their own details.
 *
 * Only name, email and phone are forwarded — a password reaching [updateUser]
 * from here would be a self-service password change by another name, and those
 * belong to a coordinator alone.
 */
export async function updateProfile(
  userId: string,
  input: UpdateProfileInput,
): Promise<ServiceResult<UserProfile>> {
  const result = await updateUser(userId, {
    ...(input.name !== undefined ? { name: input.name } : {}),
    ...(input.email !== undefined ? { email: input.email } : {}),
    ...(input.phone !== undefined ? { phone: input.phone } : {}),
  });

  if (!result.ok) return result;

  const profile = await getProfile(userId);
  return profile
    ? { ok: true, data: profile }
    : { ok: false, status: 404, message: "User not found" };
}
