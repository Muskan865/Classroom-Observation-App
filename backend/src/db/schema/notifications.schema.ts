import {
  boolean,
  index,
  pgTable,
  timestamp,
  uuid,
  varchar,
  pgEnum,
} from "drizzle-orm/pg-core";

import { users } from "./users.schema.js";

export const notificationTypeEnum = pgEnum(
  "notification_type",
  [
    "task_assigned",
    "observation_submitted",
    "observation_acknowledged",
    "comment_added",
  ]
);

export const notifications = pgTable(
  "notifications",
  {
    id: uuid("id").defaultRandom().primaryKey(),
    userId: uuid("user_id").notNull().references(() => users.id, {onDelete: "cascade",}),
    type: notificationTypeEnum("type").notNull(),
    title: varchar("title", {length: 150,}).notNull(),
    message: varchar("message", {length: 500,}).notNull(),
    observationId: uuid("observation_id"),
    taskId: uuid("task_id"),
    isRead: boolean("is_read").default(false).notNull(),
    createdAt: timestamp("created_at", {withTimezone: true,}).defaultNow().notNull(),
},
  (table) => ({
    userIndex: index("idx_notification_user")
      .on(table.userId),

    unreadIndex: index("idx_notification_unread")
      .on(table.userId, table.isRead),
  })
);