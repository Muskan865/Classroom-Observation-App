import {
  index,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
  uuid,
  date,
  pgEnum,
} from "drizzle-orm/pg-core";

import { observationTasks } from "./observerAssignments.schema.js";
import { classAssignments } from "./teacherAssignments.schema.js";
import { users } from "./users.schema.js";

export const observationStatusEnum = pgEnum(
  "observation_status",
  [
    "draft",
    "submitted",
    "acknowledged",
  ]
);

export const observations = pgTable(
  "observations",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    // Null marks a self-initiated observation: the observer wrote it without a
    // coordinator ever raising a formal assignment.
    taskId: uuid("task_id").references(() => observationTasks.id, {onDelete: "cascade",}),
    // Named directly rather than reached through the task, so both origins
    // answer "which class is this?" the same way.
    classAssignmentId: uuid("class_assignment_id").notNull().references(() => classAssignments.id, {onDelete: "cascade",}),
    // Who wrote it. Until self-initiated observations existed the observer was
    // only implied by the task, which no longer holds — and ownership on every
    // read and write is decided by this column.
    observerId: uuid("observer_id").notNull().references(() => users.id, {onDelete: "restrict",}),
    observationDate: date("observation_date").notNull(),
    startedAt: timestamp("started_at", { withTimezone: true,}),
    submittedAt: timestamp("submitted_at", {withTimezone: true,}),
    strengths: text("strengths"),
    areasForImprovement: text("areas_for_improvement"),
    actionItems: text("action_items"),
    overallSummary: text("overall_summary"),
    status: observationStatusEnum("status").default("draft").notNull(),
    acknowledgedAt: timestamp("acknowledged_at", {withTimezone: true,}),
  },
  (table) => ({
    // One observation per task. Postgres counts NULLs as distinct here, so any
    // number of self-initiated rows coexist under this same index.
    taskUnique: uniqueIndex("uq_observation_task").on(
      table.taskId
    ),

    classAssignmentIndex: index("idx_observation_class_assignment").on(
      table.classAssignmentId
    ),

    observerIndex: index("idx_observation_observer").on(
      table.observerId
    ),

    taskIndex: index("idx_observation_task").on(
      table.taskId
    ),

    statusIndex: index("idx_observation_status").on(
      table.status
    ),

    dateIndex: index("idx_observation_date").on(
      table.observationDate
    ),
  })
);