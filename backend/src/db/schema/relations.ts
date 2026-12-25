import { relations } from "drizzle-orm";

import { branches } from "./branches.schema.js";
import { users } from "./users.schema.js";
import { classes } from "./classes.schema.js";
import { classAssignments } from "./teacherAssignments.schema.js";
import { observationTasks } from "./observerAssignments.schema.js";
import { observations } from "./observations.schema.js";
import { observationComments } from "./comments.schema.js";
import { notifications } from "./notifications.schema.js";

export const branchesRelations = relations(branches, ({ many }) => ({
  users: many(users),
  classes: many(classes),
}));

export const usersRelations = relations(users, ({ one, many }) => ({
  branch: one(branches, {
    fields: [users.branchId],
    references: [branches.id],
  }),

  teachingAssignments: many(classAssignments),

  assignedTasks: many(observationTasks, {
    relationName: "observerTasks",
  }),

  createdTasks: many(observationTasks, {
    relationName: "assignedByTasks",
  }),

  acknowledgedObservations: many(observations),

  comments: many(observationComments),

  notifications: many(notifications),
}));

export const classesRelations = relations(classes, ({ one, many }) => ({
  branch: one(branches, {
    fields: [classes.branchId],
    references: [branches.id],
  }),

  assignments: many(classAssignments),
}));

export const classAssignmentsRelations = relations(
  classAssignments,
  ({ one, many }) => ({
    class: one(classes, {
      fields: [classAssignments.classId],
      references: [classes.id],
    }),

    teacher: one(users, {
      fields: [classAssignments.teacherId],
      references: [users.id],
    }),

    observationTasks: many(observationTasks),
  })
);

export const observationTasksRelations = relations(
  observationTasks,
  ({ one, many }) => ({
    assignment: one(classAssignments, {
      fields: [observationTasks.classAssignmentId],
      references: [classAssignments.id],
    }),

    observer: one(users, {
      relationName: "observerTasks",
      fields: [observationTasks.observerId],
      references: [users.id],
    }),

    observation: one(observations),
  })
);

export const observationsRelations = relations(
  observations,
  ({ one, many }) => ({
    task: one(observationTasks, {
      fields: [observations.taskId],
      references: [observationTasks.id],
    }),

    comments: many(observationComments),
  })
);

export const observationCommentsRelations = relations(
  observationComments,
  ({ one }) => ({
    observation: one(observations, {
      fields: [observationComments.observationId],
      references: [observations.id],
    }),

    author: one(users, {
      fields: [observationComments.authorId],
      references: [users.id],
    }),
  })
);

export const notificationsRelations = relations(
  notifications,
  ({ one }) => ({
    user: one(users, {
      fields: [notifications.userId],
      references: [users.id],
    }),
  })
);