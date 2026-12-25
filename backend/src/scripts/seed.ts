/**
 * Idempotent development seed.
 *
 *   npm run seed
 *
 * Re-running it never duplicates rows: every insert is keyed on the natural
 * unique index already defined in the schema. Intended for local/demo
 * environments — do not run it against production data.
 */
import "dotenv/config";
import process from "node:process";
import bcrypt from "bcryptjs";
import { and, eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";

const PASSWORD = process.env["SEED_PASSWORD"] ?? "Password123!";
const ACADEMIC_YEAR = "2025-2026";
const TERM_START = "2025-08-01";

type SeedStatus = "not_started" | "draft" | "submitted" | "acknowledged";

interface SeedClass {
  subject: string;
  gradeLevel: string;
  teacher: { name: string; email: string; phone: string };
  dueDate: string;
  status: SeedStatus;
}

interface SeedCampus {
  branch: string;
  observer: { name: string; email: string; phone: string };
  classes: SeedClass[];
}

/** Branch names must match the two campuses already in the database exactly —
 *  `ensureBranch` keys on `branches.name`, so a typo creates a third campus. */
const CAMPUSES: SeedCampus[] = [
  {
    branch: "Early Years Campus (PG – Gr 3)",
    observer: {
      name: "Tariq Hassan",
      email: "tariq.hassan@bridgeschool.edu",
      phone: "+971500000101",
    },
    classes: [
      {
        subject: "Early Literacy",
        gradeLevel: "PG",
        teacher: {
          name: "Ayesha Noor",
          email: "ayesha.noor@bridgeschool.edu",
          phone: "+971500000201",
        },
        dueDate: "2025-09-05",
        status: "acknowledged",
      },
      {
        subject: "Numeracy",
        gradeLevel: "Grade 1",
        teacher: {
          name: "Bilal Ahmed",
          email: "bilal.ahmed@bridgeschool.edu",
          phone: "+971500000202",
        },
        dueDate: "2025-09-12",
        status: "submitted",
      },
      // Hina holds two classes, so her dashboard shows more than one subject
      // card — one reviewed, one still waiting on her.
      {
        subject: "English Literacy",
        gradeLevel: "Grade 2",
        teacher: {
          name: "Hina Farooq",
          email: "hina.farooq@bridgeschool.edu",
          phone: "+971500000203",
        },
        dueDate: "2025-09-19",
        status: "acknowledged",
      },
      {
        subject: "English",
        gradeLevel: "Grade 3",
        teacher: {
          name: "Hina Farooq",
          email: "hina.farooq@bridgeschool.edu",
          phone: "+971500000203",
        },
        dueDate: "2025-10-03",
        status: "submitted",
      },
      {
        subject: "Science",
        gradeLevel: "Grade 3",
        teacher: {
          name: "Imran Sheikh",
          email: "imran.sheikh@bridgeschool.edu",
          phone: "+971500000204",
        },
        dueDate: "2025-09-26",
        status: "submitted",
      },
    ],
  },
  {
    branch: "Upper School Campus (Gr 4 – 9)",
    observer: {
      name: "Sana Rauf",
      email: "sana.rauf@bridgeschool.edu",
      phone: "+971500000102",
    },
    classes: [
      {
        subject: "Mathematics",
        gradeLevel: "Grade 4",
        teacher: {
          name: "Zainab Malik",
          email: "zainab.malik@bridgeschool.edu",
          phone: "+971500000205",
        },
        dueDate: "2025-09-08",
        status: "submitted",
      },
      {
        subject: "Physics",
        gradeLevel: "Grade 6",
        teacher: {
          name: "Omar Siddiqui",
          email: "omar.siddiqui@bridgeschool.edu",
          phone: "+971500000206",
        },
        dueDate: "2025-09-15",
        status: "acknowledged",
      },
      {
        subject: "History",
        gradeLevel: "Grade 8",
        teacher: {
          name: "Fatima Raza",
          email: "fatima.raza@bridgeschool.edu",
          phone: "+971500000207",
        },
        dueDate: "2025-09-22",
        status: "draft",
      },
      {
        subject: "Chemistry",
        gradeLevel: "Grade 9",
        teacher: {
          name: "Yusuf Karim",
          email: "yusuf.karim@bridgeschool.edu",
          phone: "+971500000208",
        },
        dueDate: "2025-09-29",
        status: "not_started",
      },
    ],
  },
];

async function ensureBranch(name: string) {
  await db.insert(branches).values({ name }).onConflictDoNothing();

  const [row] = await db
    .select()
    .from(branches)
    .where(eq(branches.name, name))
    .limit(1);

  if (!row) throw new Error(`Failed to seed branch "${name}"`);
  return row;
}

async function ensureUser(input: {
  name: string;
  email: string;
  phone: string | null;
  role: "coordinator" | "supervisor" | "teacher";
  branchId: string | null;
  passwordHash: string;
}) {
  await db
    .insert(users)
    .values({
      name: input.name,
      email: input.email,
      phone: input.phone,
      role: input.role,
      branchId: input.branchId,
      passwordHash: input.passwordHash,
      isActive: true,
    })
    .onConflictDoNothing();

  const [row] = await db
    .select()
    .from(users)
    .where(eq(users.email, input.email))
    .limit(1);

  if (!row) throw new Error(`Failed to seed user "${input.email}"`);
  return row;
}

async function ensureClass(
  branchId: string,
  gradeLevel: string,
  subject: string,
) {
  await db
    .insert(classes)
    .values({ branchId, gradeLevel, subject, academicYear: ACADEMIC_YEAR })
    .onConflictDoNothing();

  const [row] = await db
    .select()
    .from(classes)
    .where(
      and(
        eq(classes.branchId, branchId),
        eq(classes.gradeLevel, gradeLevel),
        eq(classes.academicYear, ACADEMIC_YEAR),
        eq(classes.subject, subject),
      ),
    )
    .limit(1);

  if (!row) throw new Error(`Failed to seed class "${subject} ${gradeLevel}"`);
  return row;
}

async function ensureAssignment(classId: string, teacherId: string) {
  await db
    .insert(classAssignments)
    .values({ classId, teacherId, startDate: TERM_START, isActive: true })
    .onConflictDoNothing();

  const [row] = await db
    .select()
    .from(classAssignments)
    .where(
      and(
        eq(classAssignments.classId, classId),
        eq(classAssignments.teacherId, teacherId),
        eq(classAssignments.startDate, TERM_START),
      ),
    )
    .limit(1);

  if (!row) throw new Error(`Failed to seed assignment for class ${classId}`);
  return row;
}

async function ensureTask(
  classAssignmentId: string,
  observerId: string,
  dueDate: string,
) {
  await db
    .insert(observationTasks)
    .values({ classAssignmentId, observerId, dueDate })
    .onConflictDoNothing();

  const [row] = await db
    .select()
    .from(observationTasks)
    .where(
      and(
        eq(observationTasks.classAssignmentId, classAssignmentId),
        eq(observationTasks.observerId, observerId),
        eq(observationTasks.dueDate, dueDate),
      ),
    )
    .limit(1);

  if (!row) throw new Error(`Failed to seed task for assignment ${classAssignmentId}`);
  return row;
}

async function ensureObservation(
  taskId: string,
  classAssignmentId: string,
  observerId: string,
  dueDate: string,
  status: SeedStatus,
) {
  if (status === "not_started") return;

  const submitted = status === "submitted" || status === "acknowledged";
  const timestamp = new Date(`${dueDate}T09:30:00Z`);

  await db
    .insert(observations)
    .values({
      taskId,
      // Both are required now, and both are knowable from the task this seed
      // creates the observation for.
      classAssignmentId,
      observerId,
      observationDate: dueDate,
      startedAt: timestamp,
      submittedAt: submitted ? timestamp : null,
      acknowledgedAt: status === "acknowledged" ? timestamp : null,
      status: status === "draft" ? "draft" : status,
      strengths: submitted ? "Clear learning objectives and strong pacing." : null,
      areasForImprovement: submitted
        ? "Give quieter students more opportunities to contribute."
        : null,
      actionItems: submitted
        ? "Plan two higher-order questions per lesson to prompt discussion."
        : null,
      overallSummary: submitted
        ? "A well-structured lesson with good student engagement."
        : null,
    })
    .onConflictDoNothing();
}

async function seed() {
  const passwordHash = await bcrypt.hash(PASSWORD, 10);

  const coordinator = await ensureUser({
    name: "Amina Yousaf",
    email: "coordinator@bridgeschool.edu",
    phone: "+971500000001",
    role: "coordinator",
    branchId: null,
    passwordHash,
  });
  console.log(`coordinator  ${coordinator.email}`);

  for (const campus of CAMPUSES) {
    const branch = await ensureBranch(campus.branch);

    const observer = await ensureUser({
      ...campus.observer,
      role: "supervisor",
      branchId: branch.id,
      passwordHash,
    });
    console.log(`observer     ${observer.email}  (${branch.name})`);

    for (const seedClass of campus.classes) {
      const teacher = await ensureUser({
        ...seedClass.teacher,
        role: "teacher",
        branchId: branch.id,
        passwordHash,
      });

      const classRow = await ensureClass(
        branch.id,
        seedClass.gradeLevel,
        seedClass.subject,
      );
      const assignment = await ensureAssignment(classRow.id, teacher.id);
      const task = await ensureTask(assignment.id, observer.id, seedClass.dueDate);
      await ensureObservation(
        task.id,
        assignment.id,
        observer.id,
        seedClass.dueDate,
        seedClass.status,
      );

      console.log(
        `  ${seedClass.gradeLevel.padEnd(8)} ${seedClass.subject.padEnd(16)}` +
          ` ${teacher.email.padEnd(36)} ${seedClass.status}`,
      );
    }
  }

  console.log(`\nDone. Every seeded account uses the password: ${PASSWORD}`);
}

seed()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error("Seed failed:", error);
    process.exit(1);
  });
