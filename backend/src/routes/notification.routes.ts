import { Router } from "express";

import {
  getNotifications,
  patchAllNotificationsRead,
  patchNotificationRead,
} from "../controllers/notification.controller.js";
import { authenticate } from "../middleware/authenticate.js";

const router = Router();

router.use(authenticate);

router.get("/", getNotifications);
router.patch("/read-all", patchAllNotificationsRead);
router.patch("/:id/read", patchNotificationRead);

export default router;
