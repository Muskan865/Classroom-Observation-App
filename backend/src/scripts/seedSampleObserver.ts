/**
 * Sample data for one observer, to exercise the observer dashboard.
 *
 *   npm run seed:observer                    # tariq.hassan@bridgeschool.edu
 *   npm run seed:observer -- someone@x.com   # any existing observer
 *
 * Idempotent like `seed.ts`: every insert is keyed on the natural unique index
 * already in the schema, so re-running it never duplicates rows. The observer
 * must already exist — this script never creates or modifies an account, and
 * never touches a password. Run `npm run seed` first.
 *
 * The spread of statuses is the point: one task in each of the four the
 * dashboard can show, so every bucket is non-empty. `not_started` is not a
 * stored value — it is what a task with no `observations` row looks like — so
 * re-running **deletes** the observation on those tasks to wind them back,
 * taking any comments with it (`observation_comments` cascades). The other
 * three are rewritten in place, which also winds an acknowledgement back to
 * submitted so that flow can be tested again.
 *
 * Two tasks share Grade 2 on purpose: it is the only way to see that a grade
 * group counts its own tasks rather than the campus total.
 */
import "dotenv/config";
import process from "node:process";
import { and, asc, eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { classes } from "../db/schema/classes.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";

const EMAIL = process.argv[2] ?? "tariq.hassan@bridgeschool.edu";
const ACADEMIC_YEAR = "2025-2026";
const TERM_START = "2025-08-01";

type SampleStatus = "not_started" | "draft" | "submitted" | "acknowledged";

interface SampleTask {
  subject: string;
  gradeLevel: string;
  /** ISO date, `YYYY-MM-DD`. */
  dueDate: string;
  /** Omitted for `not_started` — there is no observation to date. */
  observationDate?: string;
  status: SampleStatus;
}

/** Subjects are chosen not to collide with the ones `seed.ts` already gives
 *  this campus, so the two scripts add to each other rather than fight. */
const SAMPLE: SampleTask[] = [
  {
    // Assigned, untouched — the top of the observer's to-do queue.
    subject: "Music",
    gradeLevel: "PG",
    dueDate: "2026-09-04",
    status: "not_started",
  },
  {
    // Started, not submitted: still the observer's to finish, and invisible
    // to the teacher.
    subject: "Art",
    gradeLevel: "Grade 1",
    dueDate: "2026-08-28",
    observationDate: "2026-08-26",
    status: "draft",
  },
  {
    // Written up and sent — done as far as the observer is concerned, now
    // waiting on the teacher.
    subject: "Mathematics",
    gradeLevel: "Grade 2",
    dueDate: "2026-07-17",
    observationDate: "2026-07-15",
    status: "submitted",
  },
  {
    // Closed out. Shares Grade 2 with the row above.
    subject: "Science",
    gradeLevel: "Grade 2",
    dueDate: "2026-06-12",
    observationDate: "2026-06-10",
    status: "acknowledged",
  },
  {
    // A second untouched task, in a different grade.
    subject: "Physical Education",
    gradeLevel: "Grade 3",
    dueDate: "2026-09-11",
    status: "not_started",
  },
];

async function findObserver(email: string) {
  const [row] = await db
    .select({
      id: users.id,
      name: users.name,
      role: users.role,
      branchId: users.branchId,
      isActive: users.isActive,
    })
    .from(users)
    .where(eq(users.email, email))
    .limit(1);

  if (!row) {
    throw new Error(`No user with email "${email}" — run \`npm run seed\` first`);
  }
  if (row.role !== "supervisor") {
    throw new Error(`"${email}" is a ${row.role}, not an observer`);
  }
  if (!row.isActive) throw new Error(`"${email}" is deactivated`);
  if (!row.branchId) throw new Error(`"${email}" has no campus`);

  return { ...row, branchId: row.branchId };
}

/** The teachers whose classes the work is attributed to. An observer only
 *  covers their own campus, so these have to come from the same branch. */
async function findTeachers(branchId: string) {
  const rows = await db
    .select({ id: users.id, name: users.name })
    .from(users)
    .where(
      and(
        eq(users.role, "teacher"),
        eq(users.branchId, branchId),
        eq(users.isActive, true),
      ),
    )
    .orderBy(asc(users.name));

  if (rows.length === 0) {
    throw new Error("That campus has no active teachers — run `npm run seed` first");
  }
  return rows;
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
    .select({ id: classes.id })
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
    .select({ id: classAssignments.id })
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
    .select({ id: observationTasks.id })
    .from(observationTasks)
    .where(
      and(
        eq(observationTasks.classAssignmentId, classAssignmentId),
        eq(observationTasks.observerId, observerId),
        eq(observationTasks.dueDate, dueDate),
      ),
    )
    .limit(1);

  if (!row) throw new Error(`Failed to seed task due ${dueDate}`);
  return row;
}

/**
 * Puts the task into the sampled state, overwriting whatever is there.
 *
 * `not_started` is the absence of a row, so reaching it means deleting — that
 * is what makes the state reachable again after the app has been used to start
 * an observation against this task.
 */
async function ensureObservation(
  taskId: string,
  classAssignmentId: string,
  observerId: string,
  sample: SampleTask,
) {
  if (sample.status === "not_started") {
    await db.delete(observations).where(eq(observations.taskId, taskId));
    return;
  }

  const { status, observationDate } = sample;
  if (!observationDate) {
    throw new Error(`"${sample.subject}" is ${status} but has no observationDate`);
  }

  const submitted = status !== "draft";
  const timestamp = new Date(`${observationDate}T09:30:00Z`);

  const values = {
    taskId,
    classAssignmentId,
    observerId,
    observationDate,
    startedAt: timestamp,
    submittedAt: submitted ? timestamp : null,
    acknowledgedAt: status === "acknowledged" ? timestamp : null,
    status,
    strengths: submitted
      ? "Well-paced lesson with clear modelling. Pupils could explain their " +
        "reasoning back without prompting."
      : null,
    areasForImprovement: submitted
      ? "Questioning stayed with the same few pupils. Quieter children were " +
        "not drawn in until the plenary."
      : null,
    actionItems: submitted
      ? "Use lolly-stick or cold-call questioning. Plan one paired task per " +
        "lesson so every pupil rehearses their answer."
      : null,
    overallSummary: submitted
      ? "A confident, well-structured lesson with good subject knowledge."
      : null,
  };

  await db
    .insert(observations)
    .values(values)
    .onConflictDoUpdate({ target: observations.taskId, set: values });
}

async function seed() {
  const observer = await findObserver(EMAIL);
  const teachers = await findTeachers(observer.branchId);

  console.log(`observer  ${observer.name} <${EMAIL}>`);
  console.log(`teachers  ${teachers.length} on this campus\n`);

  for (const [index, sample] of SAMPLE.entries()) {
    // Spread the work across whoever is on the campus, wrapping if there are
    // fewer teachers than sample tasks.
    const teacher = teachers[index % teachers.length]!;

    const classRow = await ensureClass(
      observer.branchId,
      sample.gradeLevel,
      sample.subject,
    );
    const assignment = await ensureAssignment(classRow.id, teacher.id);
    const task = await ensureTask(assignment.id, observer.id, sample.dueDate);
    await ensureObservation(task.id, assignment.id, observer.id, sample);

    console.log(
      `  ${sample.gradeLevel.padEnd(8)} ${sample.subject.padEnd(20)}` +
        ` ${teacher.name.padEnd(16)} ${sample.status}`,
    );
  }

  // Completed once the observer has submitted, acknowledged or not — the rule
  // in `isCompleted`, which the dashboard shares with the coordinator's view.
  const completed = SAMPLE.filter(
    (s) => s.status === "submitted" || s.status === "acknowledged",
  ).length;
  const grades = new Set(SAMPLE.map((s) => s.gradeLevel));

  console.log(
    `\nThis script seeds: ${SAMPLE.length} total, ` +
      `${SAMPLE.length - completed} pending, ${completed} completed, ` +
      `across ${grades.size} grade groups.`,
  );
  console.log(
    "The dashboard will show more if `npm run seed` also assigned this " +
      "observer tasks.",
  );
}

seed()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error("Sample observer seed failed:", error);
    process.exit(1);
  });
