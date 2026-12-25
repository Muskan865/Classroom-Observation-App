import {
  index,
  pgTable,
  timestamp,
  uniqueIndex,
  uuid,
  varchar,
} from "drizzle-orm/pg-core";

import { branches } from "./branches.schema.js";

export const classes = pgTable(
  "classes",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    branchId: uuid("branch_id").notNull().references(() => branches.id, {onDelete: "cascade",}),
    gradeLevel: varchar("grade_level", { length: 50, }).notNull(),
    academicYear: varchar("academic_year", { length: 20, }).notNull(),
    subject: varchar("subject", { length: 100, }).notNull(),
  },
  (table) => ({
    // A grade runs one class per subject, so the subject is part of what makes
    // a class unique — without it a campus could only ever have one Grade 2.
    classUnique: uniqueIndex("uq_classes")
      .on(
        table.branchId,
        table.gradeLevel,
        table.academicYear,
        table.subject
      ),
    branchIndex: index("idx_classes_branch")
      .on(table.branchId),
  })
);