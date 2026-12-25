import {
  index,
  pgTable,
  text,
  timestamp,
  uuid,
} from "drizzle-orm/pg-core";

import { observations } from "./observations.schema.js";
import { users } from "./users.schema.js";

export const observationComments = pgTable(
  "observation_comments",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    observationId: uuid("observation_id").notNull().references(() => observations.id, {onDelete: "cascade",}),
    authorId: uuid("author_id").notNull().references(() => users.id, {onDelete: "restrict",}),
    content: text("content").notNull(),
    createdAt: timestamp("created_at", {withTimezone: true,}).defaultNow().notNull(),},
  (table) => ({
    observationIndex: index(
      "idx_comment_observation"
    ).on(table.observationId),

    authorIndex: index(
      "idx_comment_author"
    ).on(table.authorId),
  })
);