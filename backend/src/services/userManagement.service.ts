import bcrypt from "bcryptjs";
import { and, asc, count, eq, ne } from "drizzle-orm";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { observationComments } from "../db/schema/comments.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";
import type {
  CreateUserInput,
  DeleteUserOutcome,
  ManagedUser,
  ServiceResult,
  TeacherClassOption,
  UpdateUserInput,
  UserRole,
} from "../types/userManagement.js";
import { compareGrades } from "../utils/grade.util.js";
import { isUuid } from "../utils/uuid.util.js";

const ROLES: UserRole[] = ["coordinator", "supervisor", "teacher"];
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const MIN_PASSWORD_LENGTH = 8;

export function isRole(value: unknown): value is UserRole {
  return typeof value === "string" && ROLES.includes(value as UserRole);
}

function fail(status: number, message: string) {
  return { ok: false as const, status, message };
}

/** Postgres unique-violation, in case two coordinators submit at once. */
function isUniqueViolation(error: unknown): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    (error as { code?: string }).code === "23505"
  );
}

async function assertContactAvailable(
  email: string,
  phone: string | null,
  excludeUserId?: string,
): Promise<{ ok: true } | { ok: false; status: number; message: string }> {
  const emailMatch = await db
    .select({ id: users.id })
    .from(users)
    .where(
      excludeUserId
        ? and(eq(users.email, email), ne(users.id, excludeUserId))
        : eq(users.email, email),
    )
    .limit(1);

  if (emailMatch.length > 0) {
    return fail(409, "Another user already uses that email address");
  }

  if (phone) {
    const phoneMatch = await db
      .select({ id: users.id })
      .from(users)
      .where(
        excludeUserId
          ? and(eq(users.phone, phone), ne(users.id, excludeUserId))
          : eq(users.phone, phone),
      )
      .limit(1);

    if (phoneMatch.length > 0) {
      return fail(409, "Another user already uses that phone number");
    }
  }

  return { ok: true };
}

/** Non-coordinators must belong to a branch (enforced by chk_branch_required,
 *  checked here so the client gets a message rather than a 500). */
async function resolveBranch(
  role: UserRole,
  branchId: string | null,
): Promise<{ ok: true; branchId: string | null } | { ok: false; status: number; message: string }> {
  if (role === "coordinator") return { ok: true, branchId: branchId ?? null };

  if (!branchId) {
    return fail(400, "Teachers and observers must be assigned to a campus");
  }

  const [branch] = await db
    .select({ id: branches.id })
    .from(branches)
    .where(eq(branches.id, branchId))
    .limit(1);

  if (!branch) return fail(404, "Campus not found");

  return { ok: true, branchId };
}

export async function listUsers(options: {
  id?: string;
  role?: UserRole;
  includeInactive?: boolean;
}): Promise<ManagedUser[]> {
  const filters = [];
  if (options.id) filters.push(eq(users.id, options.id));
  if (options.role) filters.push(eq(users.role, options.role));
  if (!options.includeInactive) filters.push(eq(users.isActive, true));

  const [userRows, teachingRows, teacherTaskRows, observerTaskRows] =
    await Promise.all([
      db
        .select({
          id: users.id,
          name: users.name,
          email: users.email,
          phone: users.phone,
          role: users.role,
          branchId: users.branchId,
          branchName: branches.name,
          isActive: users.isActive,
        })
        .from(users)
        .leftJoin(branches, eq(branches.id, users.branchId))
        .where(filters.length > 0 ? and(...filters) : undefined)
        .orderBy(asc(users.name)),

      db
        .select({
          teacherId: classAssignments.teacherId,
          gradeLevel: classes.gradeLevel,
        })
        .from(classAssignments)
        .innerJoin(classes, eq(classes.id, classAssignments.classId))
        .where(eq(classAssignments.isActive, true)),

      // Observations a teacher is subject to, via their class postings.
      db
        .select({ teacherId: classAssignments.teacherId, total: count() })
        .from(observationTasks)
        .innerJoin(
          classAssignments,
          eq(classAssignments.id, observationTasks.classAssignmentId),
        )
        .groupBy(classAssignments.teacherId),

      db
        .select({ observerId: observationTasks.observerId, total: count() })
        .from(observationTasks)
        .groupBy(observationTasks.observerId),
    ]);

  const classesByTeacher = new Map<string, string[]>();
  for (const row of teachingRows) {
    const entry = classesByTeacher.get(row.teacherId) ?? [];
    if (!entry.includes(row.gradeLevel)) entry.push(row.gradeLevel);
    classesByTeacher.set(row.teacherId, entry);
  }

  const countByTeacher = new Map(teacherTaskRows.map((r) => [r.teacherId, r.total]));
  const countByObserver = new Map(observerTaskRows.map((r) => [r.observerId, r.total]));

  return userRows.map((user) => ({
    id: user.id,
    name: user.name,
    email: user.email,
    phone: user.phone,
    role: user.role,
    branchId: user.branchId,
    branchName: user.branchName,
    isActive: user.isActive,
    classes:
      user.role === "teacher"
        ? (classesByTeacher.get(user.id) ?? []).sort(compareGrades)
        : [],
    observationCount:
      user.role === "teacher"
        ? (countByTeacher.get(user.id) ?? 0)
        : user.role === "supervisor"
          ? (countByObserver.get(user.id) ?? 0)
          : 0,
  }));
}

async function findManagedUser(id: string): Promise<ManagedUser | null> {
  const [user] = await listUsers({ id, includeInactive: true });
  return user ?? null;
}

/** The transaction handle drizzle hands to `db.transaction`. */
type Tx = Parameters<Parameters<typeof db.transaction>[0]>[0];

/** Today as `YYYY-MM-DD`, the granularity `class_assignments` dates use. */
function today(): string {
  return new Date().toISOString().slice(0, 10);
}

/** Rejects ids that are not classes at [branchId], so a teacher can never end
 *  up holding a class at a campus they do not belong to. */
async function checkClassIds(
  classIds: unknown,
  branchId: string,
): Promise<{ ok: true; classIds: Set<string> } | { ok: false; status: number; message: string }> {
  if (!Array.isArray(classIds) || classIds.some((id) => !isUuid(id))) {
    return fail(400, "classIds must be an array of class ids");
  }

  const wanted = new Set(classIds as string[]);
  if (wanted.size === 0) return { ok: true, classIds: wanted };

  const onCampus = await db
    .select({ id: classes.id })
    .from(classes)
    .where(eq(classes.branchId, branchId));

  const available = new Set(onCampus.map((row) => row.id));
  for (const id of wanted) {
    if (!available.has(id)) {
      return fail(409, "A teacher can only be given classes at their own campus");
    }
  }

  return { ok: true, classIds: wanted };
}

/**
 * Brings the teacher's assignments in line with [wanted].
 *
 * Nothing is deleted. A dropped class is marked inactive and end-dated, because
 * observations and tasks hang off `class_assignments` and cascade from it, so a
 * delete would take that history with it. Re-adding a class revives the same
 * row rather than opening a second one under a new start date.
 */
async function syncTeacherClasses(
  tx: Tx,
  teacherId: string,
  wanted: Set<string>,
): Promise<void> {
  const existing = await tx
    .select({
      id: classAssignments.id,
      classId: classAssignments.classId,
      startDate: classAssignments.startDate,
      isActive: classAssignments.isActive,
    })
    .from(classAssignments)
    .where(eq(classAssignments.teacherId, teacherId));

  const held = new Map(existing.map((row) => [row.classId, row]));
  const now = today();

  for (const classId of wanted) {
    const row = held.get(classId);

    if (!row) {
      await tx
        .insert(classAssignments)
        .values({ classId, teacherId, startDate: now, isActive: true })
        .onConflictDoNothing();
    } else if (!row.isActive) {
      await tx
        .update(classAssignments)
        .set({ isActive: true, endDate: null })
        .where(eq(classAssignments.id, row.id));
    }
  }

  for (const row of existing) {
    if (!row.isActive || wanted.has(row.classId)) continue;
    await tx
      .update(classAssignments)
      .set({
        isActive: false,
        // chk_assignment_dates wants endDate >= startDate, which a
        // future-dated assignment would otherwise break.
        endDate: row.startDate > now ? row.startDate : now,
      })
      .where(eq(classAssignments.id, row.id));
  }
}

export async function createUser(
  input: CreateUserInput,
): Promise<ServiceResult<ManagedUser>> {
  const name = input.name?.trim();
  const email = input.email?.trim().toLowerCase();
  const phone = input.phone?.trim() || null;
  const password = input.password;

  if (!name || !email || !password || !input.role) {
    return fail(400, "Name, email, password and role are required");
  }

  if (!isRole(input.role)) return fail(400, "Invalid role");
  if (!EMAIL.test(email)) return fail(400, "Enter a valid email address");

  if (password.length < MIN_PASSWORD_LENGTH) {
    return fail(400, `Password must be at least ${MIN_PASSWORD_LENGTH} characters`);
  }

  const branch = await resolveBranch(input.role, input.branchId ?? null);
  if (!branch.ok) return branch;

  // A teacher with no classes cannot be observed, which makes the account
  // useless and invisible to the coordinator's own assignment form — so the
  // classes are part of creating one, not a follow-up step.
  let wanted = new Set<string>();
  if (input.role === "teacher") {
    if (!Array.isArray(input.classIds) || input.classIds.length === 0) {
      return fail(400, "Pick at least one class for this teacher");
    }

    const checked = await checkClassIds(input.classIds, branch.branchId!);
    if (!checked.ok) return checked;
    wanted = checked.classIds;
  }

  const available = await assertContactAvailable(email, phone);
  if (!available.ok) return available;

  const passwordHash = await bcrypt.hash(password, 10);

  try {
    const created = await db.transaction(async (tx) => {
      const [row] = await tx
        .insert(users)
        .values({
          name,
          email,
          phone,
          passwordHash,
          role: input.role,
          branchId: branch.branchId,
          isActive: true,
        })
        .returning({ id: users.id });

      if (!row) return null;

      // Same transaction as the account: a teacher is never briefly classless.
      if (wanted.size > 0) await syncTeacherClasses(tx, row.id, wanted);
      return row;
    });

    if (!created) return fail(500, "Failed to create the user");

    const user = await findManagedUser(created.id);
    return user
      ? { ok: true, data: user }
      : fail(500, "User created but could not be read back");
  } catch (error) {
    if (isUniqueViolation(error)) {
      return fail(409, "Another user already uses that email or phone number");
    }
    throw error;
  }
}

export async function updateUser(
  id: string,
  input: UpdateUserInput,
): Promise<ServiceResult<ManagedUser>> {
  const [existing] = await db
    .select({
      id: users.id,
      email: users.email,
      phone: users.phone,
      role: users.role,
      branchId: users.branchId,
    })
    .from(users)
    .where(eq(users.id, id))
    .limit(1);

  if (!existing) return fail(404, "User not found");

  const patch: Record<string, unknown> = { updatedAt: new Date() };

  if (input.name !== undefined) {
    const name = input.name.trim();
    if (!name) return fail(400, "Name cannot be empty");
    patch["name"] = name;
  }

  const email = input.email?.trim().toLowerCase();
  if (email !== undefined) {
    if (!EMAIL.test(email)) return fail(400, "Enter a valid email address");
    patch["email"] = email;
  }

  const phone = input.phone === undefined ? undefined : input.phone?.trim() || null;
  if (phone !== undefined) patch["phone"] = phone;

  if (input.password !== undefined) {
    if (input.password.length < MIN_PASSWORD_LENGTH) {
      return fail(400, `Password must be at least ${MIN_PASSWORD_LENGTH} characters`);
    }
    patch["passwordHash"] = await bcrypt.hash(input.password, 10);
  }

  if (input.role !== undefined && !isRole(input.role)) {
    return fail(400, "Invalid role");
  }

  const role = input.role ?? existing.role;
  if (input.role !== undefined) patch["role"] = input.role;

  // Role and campus are validated together: changing either can break
  // chk_branch_required on its own.
  if (input.role !== undefined || input.branchId !== undefined) {
    const branch = await resolveBranch(
      role,
      input.branchId === undefined ? existing.branchId : input.branchId,
    );
    if (!branch.ok) return branch;
    patch["branchId"] = branch.branchId;
  }

  if (input.isActive !== undefined) patch["isActive"] = input.isActive;

  // Classes belong to a campus, so moving a teacher invalidates every class
  // they hold. Rather than silently stranding them, the new load is required.
  const nextBranchId =
    input.branchId === undefined ? existing.branchId : input.branchId;
  const branchMoved = nextBranchId !== existing.branchId;
  const wasTeacher = existing.role === "teacher";
  const isTeacher = role === "teacher";

  let nextClasses: Set<string> | null = null;

  if (isTeacher && input.classIds !== undefined) {
    const checked = await checkClassIds(input.classIds, nextBranchId!);
    if (!checked.ok) return checked;
    if (checked.classIds.size === 0) {
      return fail(400, "A teacher must hold at least one class");
    }
    nextClasses = checked.classIds;
  } else if (isTeacher && branchMoved) {
    return fail(400, "Pick the classes for the teacher's new campus");
  } else if (wasTeacher && !isTeacher) {
    // No longer a teacher, so the classes are retired rather than left active
    // and turning up in the coordinator's assignment options.
    nextClasses = new Set();
  }

  if (email !== undefined || phone !== undefined) {
    const available = await assertContactAvailable(
      email ?? existing.email,
      phone === undefined ? existing.phone : phone,
      id,
    );
    if (!available.ok) return available;
  }

  try {
    await db.transaction(async (tx) => {
      await tx.update(users).set(patch).where(eq(users.id, id));
      if (nextClasses) await syncTeacherClasses(tx, id, nextClasses);
    });
  } catch (error) {
    if (isUniqueViolation(error)) {
      return fail(409, "Another user already uses that email or phone number");
    }
    throw error;
  }

  const user = await findManagedUser(id);
  return user ? { ok: true, data: user } : fail(404, "User not found");
}

/** Removes the user outright when nothing references them, otherwise
 *  deactivates so observation history stays intact. */
export async function deleteUser(
  id: string,
): Promise<ServiceResult<DeleteUserOutcome>> {
  const [existing] = await db
    .select({ id: users.id, name: users.name, isActive: users.isActive })
    .from(users)
    .where(eq(users.id, id))
    .limit(1);

  if (!existing) return fail(404, "User not found");

  // Class postings are not history in themselves — they are only the wiring
  // between a teacher and their classes, and every teacher now has some. What
  // decides this is whether anything hangs off one: `observation_tasks` and
  // `observations` both cascade from `class_assignments`, so removing a posting
  // with work attached would quietly take that work with it.
  const [taskedThrough, observedThrough, observing, commenting, wroteUp] =
    await Promise.all([
      db
        .select({ id: observationTasks.id })
        .from(observationTasks)
        .innerJoin(
          classAssignments,
          eq(classAssignments.id, observationTasks.classAssignmentId),
        )
        .where(eq(classAssignments.teacherId, id))
        .limit(1),
      db
        .select({ id: observations.id })
        .from(observations)
        .innerJoin(
          classAssignments,
          eq(classAssignments.id, observations.classAssignmentId),
        )
        .where(eq(classAssignments.teacherId, id))
        .limit(1),
      db
        .select({ id: observationTasks.id })
        .from(observationTasks)
        .where(eq(observationTasks.observerId, id))
        .limit(1),
      db
        .select({ id: observationComments.id })
        .from(observationComments)
        .where(eq(observationComments.authorId, id))
        .limit(1),
      // Only self-initiated work makes this decisive — an observation raised
      // from a task is already caught by the task check above.
      db
        .select({ id: observations.id })
        .from(observations)
        .where(eq(observations.observerId, id))
        .limit(1),
    ]);

  const referenced =
    taskedThrough.length > 0 ||
    observedThrough.length > 0 ||
    observing.length > 0 ||
    commenting.length > 0 ||
    wroteUp.length > 0;

  if (!referenced) {
    await db.transaction(async (tx) => {
      // Nothing hangs off these, so the postings go with the account they
      // describe rather than blocking its removal.
      await tx.delete(classAssignments).where(eq(classAssignments.teacherId, id));
      await tx.delete(users).where(eq(users.id, id));
    });
    return {
      ok: true,
      data: { removed: true, message: `${existing.name} was removed` },
    };
  }

  await db
    .update(users)
    .set({ isActive: false, updatedAt: new Date() })
    .where(eq(users.id, id));

  return {
    ok: true,
    data: {
      removed: false,
      message: `${existing.name} has observation records, so the account was deactivated instead of deleted`,
    },
  };
}


async function findTeacher(
  id: string,
): Promise<
  { ok: true; branchId: string } | { ok: false; status: number; message: string }
> {
  const [teacher] = await db
    .select({ role: users.role, branchId: users.branchId })
    .from(users)
    .where(eq(users.id, id))
    .limit(1);

  if (!teacher) return fail(404, "User not found");
  if (teacher.role !== "teacher") {
    return fail(409, "Only teachers are assigned to classes");
  }
  if (!teacher.branchId) {
    return fail(409, "That teacher has no campus, so there are no classes to hold");
  }

  return { ok: true, branchId: teacher.branchId };
}

/** Every class at the teacher's campus, each flagged with whether they hold it
 *  — one request, because the assignment screen renders both together. */
export async function listTeacherClasses(
  teacherId: string,
): Promise<ServiceResult<TeacherClassOption[]>> {
  const teacher = await findTeacher(teacherId);
  if (!teacher.ok) return teacher;

  const rows = await db
    .select({
      id: classes.id,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      subject: classes.subject,
      assignmentId: classAssignments.id,
    })
    .from(classes)
    // Joined on the teacher as well, so an unheld class still returns a row.
    .leftJoin(
      classAssignments,
      and(
        eq(classAssignments.classId, classes.id),
        eq(classAssignments.teacherId, teacherId),
        eq(classAssignments.isActive, true),
      ),
    )
    .where(eq(classes.branchId, teacher.branchId));

  return {
    ok: true,
    data: rows
      .map((row) => ({
        id: row.id,
        gradeLevel: row.gradeLevel,
        academicYear: row.academicYear,
        subject: row.subject,
        assigned: row.assignmentId !== null,
      }))
      .sort(
        (a, b) =>
          compareGrades(a.gradeLevel, b.gradeLevel) ||
          a.subject.localeCompare(b.subject),
      ),
  };
}

/**
 * Replaces the teacher's classes with exactly [classIds].
 *
 * Nothing is ever deleted. Dropping a class marks its assignment inactive and
 * dates it, because observations and tasks both hang off `class_assignments`
 * and cascade from it — deleting a row would take that history with it. Adding
 * a class the teacher held before revives that same row instead of opening a
 * second one, which `uq_assignment` would otherwise allow under a new start
 * date.
 */
export async function setTeacherClasses(
  teacherId: string,
  classIds: unknown,
): Promise<ServiceResult<TeacherClassOption[]>> {
  const teacher = await findTeacher(teacherId);
  if (!teacher.ok) return teacher;

  const checked = await checkClassIds(classIds, teacher.branchId);
  if (!checked.ok) return checked;

  if (checked.classIds.size === 0) {
    return fail(400, "A teacher must hold at least one class");
  }

  await db.transaction((tx) => syncTeacherClasses(tx, teacherId, checked.classIds));

  return listTeacherClasses(teacherId);
}
