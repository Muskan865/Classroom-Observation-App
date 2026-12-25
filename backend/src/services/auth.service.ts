import { and, eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { users } from "../db/schema/users.schema.js";
import type { UserPayload } from "../types/user.js";
import { verifyToken } from "../utils/jwt.service.js";

export async function findActiveUser(id: string): Promise<UserPayload | null> {
  const [user] = await db
    .select({
      id: users.id,
      email: users.email,
      role: users.role,
    })
    .from(users)
    .where(and(eq(users.id, id), eq(users.isActive, true)))
    .limit(1);

  return user ?? null;
}

export function verifyAuth(token: string): UserPayload {
  if (!token) {
    throw new Error("Token is required");
  }

  try {
    return verifyToken(token);
  } catch (error) {
    throw new Error("Authentication failed: Invalid or expired token");
  }
}

export function extractToken(authHeader?: string): string | null {
  if (!authHeader) {
    return null;
  }

  const parts = authHeader.split(" ");
  if (parts.length !== 2 || parts[0]?.toLowerCase() !== "bearer") {
    return null;
  }

  return parts[1] ?? null;
}
