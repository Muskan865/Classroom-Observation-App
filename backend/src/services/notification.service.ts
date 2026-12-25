import { and, count, desc, eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { notifications } from "../db/schema/notifications.schema.js";
import { users } from "../db/schema/users.schema.js";
import type { NotificationFeed } from "../types/notification.js";

const FEED_LIMIT = 100;

export async function listNotifications(userId: string): Promise<NotificationFeed> {
  const [rows, [unread]] = await Promise.all([
    db
      .select({
        id: notifications.id,
        type: notifications.type,
        title: notifications.title,
        message: notifications.message,
        observationId: notifications.observationId,
        taskId: notifications.taskId,
        isRead: notifications.isRead,
        createdAt: notifications.createdAt,
      })
      .from(notifications)
      .where(eq(notifications.userId, userId))
      .orderBy(desc(notifications.createdAt))
      .limit(FEED_LIMIT),

    db
      .select({ total: count() })
      .from(notifications)
      .where(
        and(eq(notifications.userId, userId), eq(notifications.isRead, false)),
      ),
  ]);

  return {
    notifications: rows.map((row) => ({
      id: row.id,
      type: row.type,
      title: row.title,
      message: row.message,
      observationId: row.observationId,
      taskId: row.taskId,
      isRead: row.isRead,
      createdAt: row.createdAt.toISOString(),
    })),
    unreadCount: unread?.total ?? 0,
  };
}

/** False when the notification does not exist or belongs to someone else. */
export async function markNotificationRead(
  userId: string,
  id: string,
): Promise<boolean> {
  const updated = await db
    .update(notifications)
    .set({ isRead: true })
    .where(and(eq(notifications.id, id), eq(notifications.userId, userId)))
    .returning({ id: notifications.id });

  return updated.length > 0;
}

export async function markAllNotificationsRead(userId: string): Promise<number> {
  const updated = await db
    .update(notifications)
    .set({ isRead: true })
    .where(
      and(eq(notifications.userId, userId), eq(notifications.isRead, false)),
    )
    .returning({ id: notifications.id });

  return updated.length;
}

/**
 * Raised when a coordinator assigns an observation.
 *
 * Recipients are the observer who has to carry it out, plus every active
 * coordinator — the coordinator feed doubles as an oversight trail, so the
 * person who created the assignment sees their own entry too. Change the
 * recipient list here and every caller follows.
 */
export async function notifyObservationAssigned(input: {
  taskId: string;
  observerId: string;
  observerName: string;
  teacherName: string;
  subject: string;
  gradeLevel: string;
  dueDate: string;
}): Promise<void> {
  const coordinators = await db
    .select({ id: users.id })
    .from(users)
    .where(and(eq(users.role, "coordinator"), eq(users.isActive, true)));

  const recipientIds = new Set<string>([
    input.observerId,
    ...coordinators.map((c) => c.id),
  ]);

  const classLabel = `${input.subject}, ${input.gradeLevel}`;
  const title = `New observation assigned for ${input.teacherName} — ${classLabel}`;
  const message = `${input.observerName} is due to observe ${input.teacherName} (${classLabel}) by ${input.dueDate}.`;

  await db.insert(notifications).values(
    [...recipientIds].map((userId) => ({
      userId,
      type: "task_assigned" as const,
      // The columns are varchar(150) and varchar(500).
      title: title.slice(0, 150),
      message: message.slice(0, 500),
      taskId: input.taskId,
      isRead: false,
    })),
  );
}

/**
 * Raised when an observer submits a write-up.
 *
 * The teacher is told because the observation is now theirs to review, and
 * coordinators see it as part of the same oversight trail as assignment and
 * acknowledgement. The observer is left out — they are the one who acted.
 */
export async function notifyObservationSubmitted(input: {
  observationId: string;
  taskId: string | null;
  teacherId: string;
  observerName: string;
  teacherName: string;
  subject: string;
  gradeLevel: string;
}): Promise<void> {
  const coordinators = await db
    .select({ id: users.id })
    .from(users)
    .where(and(eq(users.role, "coordinator"), eq(users.isActive, true)));

  const recipientIds = new Set<string>([
    input.teacherId,
    ...coordinators.map((c) => c.id),
  ]);

  const classLabel = `${input.subject}, ${input.gradeLevel}`;
  const title = `New observation to review — ${classLabel}`;
  const message = `${input.observerName} submitted the observation for ${input.teacherName} (${classLabel}).`;

  await db.insert(notifications).values(
    [...recipientIds].map((userId) => ({
      userId,
      type: "observation_submitted" as const,
      title: title.slice(0, 150),
      message: message.slice(0, 500),
      observationId: input.observationId,
      taskId: input.taskId,
      isRead: false,
    })),
  );
}

/** Raised when a teacher acknowledges an observation. The observer who wrote
 *  it is told; coordinators see it as part of the same oversight trail. */
export async function notifyObservationAcknowledged(input: {
  observationId: string;
  taskId: string | null;
  observerId: string;
  teacherName: string;
  subject: string;
  gradeLevel: string;
}): Promise<void> {
  const coordinators = await db
    .select({ id: users.id })
    .from(users)
    .where(and(eq(users.role, "coordinator"), eq(users.isActive, true)));

  const recipientIds = new Set<string>([
    input.observerId,
    ...coordinators.map((c) => c.id),
  ]);

  const classLabel = `${input.subject}, ${input.gradeLevel}`;
  const title = `${input.teacherName} acknowledged their observation`;
  const message = `${input.teacherName} has reviewed the observation for ${classLabel}.`;

  await db.insert(notifications).values(
    [...recipientIds].map((userId) => ({
      userId,
      type: "observation_acknowledged" as const,
      title: title.slice(0, 150),
      message: message.slice(0, 500),
      observationId: input.observationId,
      taskId: input.taskId,
      isRead: false,
    })),
  );
}

/**
 * Raised when someone adds to an observation's comment chain.
 *
 * Only the other party is told — an author does not need an alert about their
 * own comment, and this fires on every reply, so coordinators are left out to
 * keep a long back-and-forth from flooding their feed.
 */
export async function notifyCommentAdded(input: {
  observationId: string;
  taskId: string | null;
  recipientId: string;
  authorName: string;
  subject: string;
  gradeLevel: string;
}): Promise<void> {
  const classLabel = `${input.subject}, ${input.gradeLevel}`;
  const title = `${input.authorName} commented on an observation`;
  const message = `${input.authorName} replied on the observation for ${classLabel}.`;

  await db.insert(notifications).values({
    userId: input.recipientId,
    type: "comment_added" as const,
    title: title.slice(0, 150),
    message: message.slice(0, 500),
    observationId: input.observationId,
    taskId: input.taskId,
    isRead: false,
  });
}
