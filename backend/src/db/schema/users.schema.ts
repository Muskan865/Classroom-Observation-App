import { sql } from "drizzle-orm";
import {
  boolean,
  check,
  index,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
  uuid,
  varchar,
  pgEnum,
} from "drizzle-orm/pg-core";

import { branches } from "./branches.schema.js";

export const userRoleEnum = pgEnum("user_role", [
  "coordinator",
  "supervisor",
  "teacher",
]);

export const users = pgTable(
  "users",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    name: varchar("name", { length: 150, }).notNull(),
    email: varchar("email", { length: 150, }).notNull(),
    phone: varchar("phone", {length: 20, }),
    passwordHash: text("password_hash").notNull(),
    role: userRoleEnum("role").notNull(),
    branchId: uuid("branch_id").references(() => branches.id,{ onDelete: "set null",}),
    profilePicture: text("profile_picture"),
    isActive: boolean("is_active").default(true).notNull(),
    createdAt: timestamp("created_at", {withTimezone: true,}).defaultNow().notNull(),
    updatedAt: timestamp("updated_at", {withTimezone: true,}).defaultNow().notNull(),
  },
  (table) => ({
    emailUnique: uniqueIndex("uq_users_email").on(table.email),
    phoneUnique: uniqueIndex("uq_users_phone").on(table.phone),
    branchIndex: index("idx_users_branch").on(table.branchId),
    roleIndex: index("idx_users_role").on(table.role),
    activeIndex: index("idx_users_active").on(table.isActive),
    branchRequired: check(
      "chk_branch_required",
      sql`
        ${table.role} = 'coordinator'
        OR ${table.branchId} IS NOT NULL
      `
    ),
  })
);