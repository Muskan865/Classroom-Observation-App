import { sql } from "drizzle-orm";
import {
  boolean,
  check,
  date,
  index,
  pgTable,
  uniqueIndex,
  uuid,
  varchar,
} from "drizzle-orm/pg-core";

import { classes } from "./classes.schema.js";
import { users } from "./users.schema.js";

export const classAssignments = pgTable(
  "class_assignments",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    classId: uuid("class_id").notNull().references(() => classes.id, {onDelete: "cascade",}),
    teacherId: uuid("teacher_id").notNull().references(() => users.id, {onDelete: "restrict",}),
    startDate: date("start_date").notNull(),
    endDate: date("end_date"),
    isActive: boolean("is_active").default(true).notNull(),
  },
  (table) => ({
    teacherIndex: index("idx_assignment_teacher")
      .on(table.teacherId),

    classIndex: index("idx_assignment_class")
      .on(table.classId),

    activeIndex: index("idx_assignment_active")
      .on(table.isActive),

    assignmentUnique: uniqueIndex("uq_assignment")
      .on(
        table.classId,
        table.teacherId,
        table.startDate
      ),

    validDates: check(
      "chk_assignment_dates",
      sql`
        ${table.endDate} IS NULL
        OR ${table.endDate} >= ${table.startDate}
      `
    ),
  })
);