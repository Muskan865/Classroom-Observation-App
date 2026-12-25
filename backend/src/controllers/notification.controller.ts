import type { Request, Response } from "express";

import {
  listNotifications,
  markAllNotificationsRead,
  markNotificationRead,
} from "../services/notification.service.js";
import { isUuid } from "../utils/uuid.util.js";

export async function getNotifications(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const data = await listNotifications(req.user!.id);
    res.json({ success: true, data });
  } catch (error) {
    console.error("List notifications error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load notifications",
    });
  }
}

export async function patchNotificationRead(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(400).json({
        success: false,
        message: "Notification id is required",
      });
      return;
    }

    const updated = await markNotificationRead(req.user!.id, id);
    if (!updated) {
      res.status(404).json({ success: false, message: "Notification not found" });
      return;
    }

    res.json({ success: true, message: "Notification marked as read" });
  } catch (error) {
    console.error("Mark notification read error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to update the notification",
    });
  }
}

export async function patchAllNotificationsRead(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const updated = await markAllNotificationsRead(req.user!.id);
    res.json({
      success: true,
      message: "All notifications marked as read",
      data: { updated },
    });
  } catch (error) {
    console.error("Mark all notifications read error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to update the notifications",
    });
  }
}
