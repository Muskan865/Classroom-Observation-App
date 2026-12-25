/**
 * Sample data for one teacher, to exercise the teacher dashboard.
 *
 *   npm run seed:teacher                    # teacher@example.com
 *   npm run seed:teacher -- someone@x.com   # any existing teacher
 *
 * Idempotent like `seed.ts`: every insert is keyed on the natural unique
 * index already in the schema, so re-running it never duplicates rows. The
 * teacher must already exist — this script never creates or modifies an
 * account, and never touches a password.
 *
 * Re-running also rewrites the observations back to the state below, which
 * winds an acknowledgement back to pending so that flow can be tested again.
 * Comments are left alone, so a chain built up while testing survives.
 *
 * The spread of statuses is deliberate. It covers what the dashboard has to
 * get right: a subject observed more than once, a subject never observed, one
 * observation still waiting on the teacher, and a draft that must stay hidden
 * from them.
 */
import "dotenv/config";
import process from "node:process";
import { and, eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { classes } from "../db/schema/classes.schema.js";
import { classAssignments } from "../db/schema/teacherAssignments.schema.js";
import { observationTasks } from "../db/schema/observerAssignments.schema.js";
import { observations } from "../db/schema/observations.schema.js";
import { users } from "../db/schema/users.schema.js";

const EMAIL = process.argv[2] ?? "teacher@example.com";
const ACADEMIC_YEAR = "2025-2026";
const TERM_START = "2025-08-01";

type SampleStatus = "draft" | "submitted" | "acknowledged";

interface SampleObservation {
  date: string;
  status: SampleStatus;
}

interface SampleClass {
  subject: string;
  gradeLevel: string;
  observations: SampleObservation[];
}

const SAMPLE: SampleClass[] = [
  {
    subject: "Mathematics",
    gradeLevel: "Grade 1",
    observations: [
      { date: "2026-05-15", status: "acknowledged" },
      // The one the dashboard surfaces under "Awaiting your response".
      { date: "2026-06-18", status: "submitted" },
    ],
  },
  {
    subject: "Science",
    gradeLevel: "Grade 2",
    observations: [{ date: "2026-04-20", status: "acknowledged" }],
  },
  {
    // Never observed — its card should read "0 obs / No observations".
    subject: "Art",
    gradeLevel: "Grade 3",
    observations: [],
  },
  {
    // The observer has started but not submitted: invisible to the teacher,
    // and absent from every count on their dashboard.
    subject: "Music",
    gradeLevel: "PG",
    observations: [{ date: "2026-07-10", status: "draft" }],
  },
];

async function findTeacher(email: string) {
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

  if (!row) throw new Error(`No user with email "${email}"`);
  if (row.role !== "teacher") {
    throw new Error(`"${email}" is a ${row.role}, not a teacher`);
  }
  if (!row.isActive) throw new Error(`"${email}" is deactivated`);
  if (!row.branchId) throw new Error(`"${email}" has no campus`);

  return { ...row, branchId: row.branchId };
}

/** An active observer on the teacher's campus, to attribute the work to. */
async function findObserver(branchId: string) {
  const [row] = await db
    .select({ id: users.id, name: users.name })
    .from(users)
    .where(
      and(
        eq(users.role, "supervisor"),
        eq(users.branchId, branchId),
        eq(users.isActive, true),
      ),
    )
    .limit(1);

  if (!row) throw new Error("That campus has no active observer");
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
 * Writes the observation, resetting one that is already there.
 *
 * Unlike the rest of the script this overwrites rather than skipping, so
 * re-running restores the demo to its documented state — including winding an
 * acknowledgement back to pending, which is what makes the acknowledge flow
 * testable more than once.
 */
async function ensureObservation(
  taskId: string,
  classAssignmentId: string,
  observerId: string,
  sample: SampleObservation,
) {
  const submitted = sample.status !== "draft";
  const timestamp = new Date(`${sample.date}T09:30:00Z`);

  const values = {
    taskId,
    classAssignmentId,
    observerId,
    observationDate: sample.date,
    startedAt: timestamp,
    submittedAt: submitted ? timestamp : null,
    acknowledgedAt: sample.status === "acknowledged" ? timestamp : null,
    status: sample.status,
    strengths: submitted
      ? "Excellent use of worked examples, with clear modelling of each " +
        "step. Pupils were confident applying the method independently."
      : null,
    areasForImprovement: submitted
      ? "Formative checks were limited to whole-class questioning. " +
        "Several pupils who struggled were not identified until the exit " +
        "ticket."
      : null,
    actionItems: submitted
      ? "Use mini-whiteboards for mid-lesson checks. Circulate more during " +
        "independent practice."
      : null,
    overallSummary: submitted
      ? "Purposeful teaching with strong pupil engagement throughout."
      : null,
  };

  await db
    .insert(observations)
    .values(values)
    .onConflictDoUpdate({ target: observations.taskId, set: values });
}

async function seed() {
  const teacher = await findTeacher(EMAIL);
  const observer = await findObserver(teacher.branchId);

  console.log(`teacher   ${teacher.name} <${EMAIL}>`);
  console.log(`observer  ${observer.name}\n`);

  for (const sample of SAMPLE) {
    const classRow = await ensureClass(
      teacher.branchId,
      sample.gradeLevel,
      sample.subject,
    );
    const assignment = await ensureAssignment(classRow.id, teacher.id);

    for (const observation of sample.observations) {
      const task = await ensureTask(assignment.id, observer.id, observation.date);
      await ensureObservation(task.id, assignment.id, observer.id, observation);
    }

    const summary =
      sample.observations.length === 0
        ? "no observations"
        : sample.observations.map((o) => `${o.date} ${o.status}`).join(", ");

    console.log(
      `  ${sample.gradeLevel.padEnd(8)} ${sample.subject.padEnd(12)} ${summary}`,
    );
  }

  // Only submitted and acknowledged work reaches the teacher.
  const shared = SAMPLE.flatMap((s) => s.observations).filter(
    (o) => o.status !== "draft",
  );
  const reviewed = shared.filter((o) => o.status === "acknowledged").length;

  console.log(
    `\nDashboard should show: ${shared.length} total, ` +
      `${shared.length - reviewed} pending, ${reviewed} reviewed, ` +
      `${SAMPLE.length} subject cards.`,
  );
}

seed()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error("Sample teacher seed failed:", error);
    process.exit(1);
  });
