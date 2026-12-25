import {
  pgTable,
  uuid,
  varchar,
  uniqueIndex,
} from "drizzle-orm/pg-core";

export const branches = pgTable(
  "branches",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    name: varchar("name", { length: 100 }).notNull(),
  },
  (table) => ({
    nameUnique: uniqueIndex("uq_branches_name").on(table.name),
  }),
);
