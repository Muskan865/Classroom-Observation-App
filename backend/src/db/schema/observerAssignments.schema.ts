import { sql } from "drizzle-orm";

import {
  check,
  date,
  index,
  pgTable,
  uniqueIndex,
  uuid,
} from "drizzle-orm/pg-core";

import { classAssignments } from "./teacherAssignments.schema.js";
import { users } from "./users.schema.js";

export const observationTasks = pgTable(
  "observation_tasks",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    classAssignmentId: uuid("class_assignment_id").notNull().references(() => classAssignments.id, {onDelete: "cascade",}),
    observerId: uuid("observer_id").notNull().references(() => users.id, {onDelete: "restrict",}),
    // The coordinator who raised the assignment. Nullable because rows that
    // predate the column have no honest value to give — and `set null` rather
    // than `restrict` so this does not quietly become a fourth reference that
    // `userManagement`'s delete check does not know to look for.
    assignedBy: uuid("assigned_by").references(() => users.id, {onDelete: "set null",}),
    dueDate: date("due_date").notNull(),
  },
  (table) => ({
    assignmentIndex: index("idx_task_assignment")
      .on(table.classAssignmentId),

    observerIndex: index("idx_task_observer")
      .on(table.observerId),

    assignedByIndex: index("idx_task_assigned_by")
      .on(table.assignedBy),

    dueDateIndex: index("idx_task_due_date")
      .on(table.dueDate),

    uniqueTask: uniqueIndex("uq_task")
      .on(
        table.classAssignmentId,
        table.observerId,
        table.dueDate
      ),
  })
);