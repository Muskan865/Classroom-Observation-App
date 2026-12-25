
export type NotificationType =
  | "task_assigned"
  | "observation_submitted"
  | "observation_acknowledged"
  | "comment_added";

export interface AppNotification {
  id: string;
  type: NotificationType;
  title: string;
  message: string;
  observationId: string | null;
  taskId: string | null;
  isRead: boolean;
  /** ISO timestamp. */
  createdAt: string;
}

export interface NotificationFeed {
  notifications: AppNotification[];
  unreadCount: number;
}
