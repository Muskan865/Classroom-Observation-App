/**
 * Empties every table and rebuilds the handover state: the two campuses, the
 * full subject list for every grade, and the five shared test accounts.
 *
 *   npm run db:reset -- --yes
 *
 * Rows only — no table is dropped and no migration is run, so the schema is
 * left exactly as the migrations left it.
 *
 * This deletes everything: all users bar the five below, and every class,
 * assignment, observation, comment and notification. It is not a top-up like
 * `npm run seed`; it is a reset, and the `--yes` flag is there so nobody fires
 * it at a database they meant to keep. Re-running it produces the same state.
 */
import "dotenv/config";
import process from "node:process";
import bcrypt from "bcryptjs";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { observationComments } from "../db/schema/comments.schema.js";
import { notifications } from "../db/schema/notifications.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { users } from "../db/schema/users.schema.js";

/** Shared with whoever takes the app over, so it stays deliberately simple. */
const PASSWORD = process.env["RESET_PASSWORD"] ?? "password";

const ACADEMIC_YEAR = "2026-2027";
const TERM_START = "2026-08-01";

const EARLY_YEARS = "Early Years Campus (PG – Gr 3)";
const UPPER_SCHOOL = "Upper School Campus (Gr 4 – 9)";

// Subjects as taught, grouped by the stage that shares a set.
const PRE_PRIMARY = ["Urdu", "English", "Math"];
const PRIMARY = [
  "Urdu",
  "English",
  "Math",
  "Islamiat",
  "Sindhi",
  "Science",
  "SST",
  "Computer",
];
const MIDDLE = [
  "Urdu",
  "English",
  "Math",
  "Islamiat",
  "Sindhi",
  "Science",
  "History",
  "Geography",
  "Computer",
];
const SENIOR = [
  "Urdu",
  "English",
  "Math",
  "Islamiat",
  "Sindhi",
  "Biology",
  "Chemistry",
  "Computer",
  "Physics",
];

interface CampusPlan {
  branch: string;
  grades: { level: string; subjects: string[] }[];
}

const CAMPUSES: CampusPlan[] = [
  {
    branch: EARLY_YEARS,
    grades: [
      { level: "PG", subjects: PRE_PRIMARY },
      { level: "KG1", subjects: PRE_PRIMARY },
      { level: "KG2", subjects: PRE_PRIMARY },
      { level: "Grade 1", subjects: PRIMARY },
      { level: "Grade 2", subjects: PRIMARY },
      { level: "Grade 3", subjects: PRIMARY },
    ],
  },
  {
    branch: UPPER_SCHOOL,
    grades: [
      { level: "Grade 4", subjects: PRIMARY },
      { level: "Grade 5", subjects: PRIMARY },
      { level: "Grade 6", subjects: MIDDLE },
      { level: "Grade 7", subjects: MIDDLE },
      { level: "Grade 8", subjects: SENIOR },
      { level: "Grade 9", subjects: SENIOR },
    ],
  },
];

type Role = "coordinator" | "supervisor" | "teacher";

interface Account {
  email: string;
  name: string;
  role: Role;
  /** Null only for the coordinator, who covers every campus. */
  branch: string | null;
}

const ACCOUNTS: Account[] = [
  { email: "admin@example.com", name: "Admin", role: "coordinator", branch: null },
  {
    email: "teacher1@example.com",
    name: "Teacher One",
    role: "teacher",
    branch: EARLY_YEARS,
  },
  {
    email: "teacher2@example.com",
    name: "Teacher Two",
    role: "teacher",
    branch: UPPER_SCHOOL,
  },
  {
    email: "observer1@example.com",
    name: "Observer One",
    role: "supervisor",
    branch: EARLY_YEARS,
  },
  {
    email: "observer2@example.com",
    name: "Observer Two",
    role: "supervisor",
    branch: UPPER_SCHOOL,
  },
];

/**
 * Which classes each teacher holds. Nothing in the app can create these — the
 * teacher/class link has no endpoint and no screen — so a class left out here
 * cannot be observed until someone adds a row by hand. Widen the grades or
 * subjects below rather than reaching for SQL.
 */
const TEACHING: { email: string; grades: string[]; subjects: string[] }[] = [
  {
    email: "teacher1@example.com",
    grades: ["PG", "Grade 2"],
    subjects: ["Urdu", "English", "Math"],
  },
  {
    email: "teacher2@example.com",
    grades: ["Grade 6", "Grade 9"],
    subjects: ["Urdu", "English", "Math"],
  },
];

function target(): string {
  const url = process.env["DATABASE_URL"];
  if (!url) {
    console.error("DATABASE_URL is not set.");
    process.exit(1);
  }
  try {
    const parsed = new URL(url);
    return `${parsed.host}${parsed.pathname}`;
  } catch {
    return "(unparseable DATABASE_URL)";
  }
}

async function reset() {
  const where = target();

  if (!process.argv.includes("--yes")) {
    console.error(
      [
        "",
        `  This will delete every row in ${where}`,
        "",
        "  Users, classes, assignments, observations, comments and alerts all go,",
        "  and only the five test accounts are written back.",
        "",
        "  Re-run with --yes if that is what you want:",
        "",
        "    npm run db:reset -- --yes",
        "",
      ].join("\n"),
    );
    process.exit(1);
  }

  console.log(`Resetting ${where}\n`);

  const passwordHash = await bcrypt.hash(PASSWORD, 10);

  await db.transaction(async (tx) => {
    // Children first: every reference into `users` is ON DELETE RESTRICT, so
    // the order here is what keeps the wipe from tripping a foreign key.
    await tx.delete(notifications);
    await tx.delete(observationComments);
    await tx.delete(observations);
    await tx.delete(observationTasks);
    await tx.delete(classAssignments);
    await tx.delete(classes);
    await tx.delete(users);
    await tx.delete(branches);
    console.log("  cleared every table");

    const branchIds = new Map<string, string>();
    for (const campus of CAMPUSES) {
      const [row] = await tx
        .insert(branches)
        .values({ name: campus.branch })
        .returning({ id: branches.id });
      branchIds.set(campus.branch, row!.id);
    }
    console.log(`  ${branchIds.size} campuses`);

    // Keyed by "branch|grade|subject" so the teaching plan below can find a
    // class without a second round trip.
    const classIds = new Map<string, string>();
    let classCount = 0;
    for (const campus of CAMPUSES) {
      const branchId = branchIds.get(campus.branch)!;
      for (const grade of campus.grades) {
        for (const subject of grade.subjects) {
          const [row] = await tx
            .insert(classes)
            .values({
              branchId,
              gradeLevel: grade.level,
              subject,
              academicYear: ACADEMIC_YEAR,
            })
            .returning({ id: classes.id });
          classIds.set(`${campus.branch}|${grade.level}|${subject}`, row!.id);
          classCount += 1;
        }
      }
    }
    console.log(`  ${classCount} classes for ${ACADEMIC_YEAR}`);

    const userIds = new Map<string, string>();
    for (const account of ACCOUNTS) {
      const [row] = await tx
        .insert(users)
        .values({
          name: account.name,
          email: account.email,
          phone: null,
          passwordHash,
          role: account.role,
          branchId: account.branch ? branchIds.get(account.branch)! : null,
          isActive: true,
        })
        .returning({ id: users.id });
      userIds.set(account.email, row!.id);
    }
    console.log(`  ${userIds.size} accounts`);

    let taught = 0;
    for (const plan of TEACHING) {
      const teacherId = userIds.get(plan.email);
      const account = ACCOUNTS.find((a) => a.email === plan.email);
      if (!teacherId || !account?.branch) {
        throw new Error(`${plan.email} is not a campus-based account`);
      }

      for (const grade of plan.grades) {
        for (const subject of plan.subjects) {
          const classId = classIds.get(`${account.branch}|${grade}|${subject}`);
          if (!classId) {
            throw new Error(
              `${account.branch} has no ${grade} ${subject} to assign`,
            );
          }
          await tx.insert(classAssignments).values({
            classId,
            teacherId,
            startDate: TERM_START,
            endDate: null,
            isActive: true,
          });
          taught += 1;
        }
      }
    }
    console.log(`  ${taught} class assignments`);
  });

  console.log("\nDone. Sign in with any of:\n");
  for (const account of ACCOUNTS) {
    const scope = account.branch ?? "all campuses";
    console.log(`  ${account.email.padEnd(24)} ${account.role.padEnd(12)} ${scope}`);
  }
  console.log(`\n  password: ${PASSWORD}`);
  console.log("\nNo observations, assignments or alerts exist yet — the");
  console.log("coordinator raises the first one from Observer Assignments.");
}

reset()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error("\nReset failed — nothing was committed:", error);
    process.exit(1);
  });
