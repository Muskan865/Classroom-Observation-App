import { Router } from "express";

import {
  getTeacherDashboard,
  getTeacherObservation,
  getTeacherObservations,
  postAcknowledgement,
  postTeacherComment,
} from "../controllers/teacherDashboard.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

router.use(authenticate, requireRole("teacher"));

router.get("/", getTeacherDashboard);
router.get("/observations", getTeacherObservations);
// `:id` is an observations.id — the task id is what the list is keyed by, but
// the chain and the write-up both hang off the observation.
router.get("/observations/:id", getTeacherObservation);
router.post("/observations/:id/comments", postTeacherComment);
router.post("/observations/:id/acknowledge", postAcknowledgement);

export default router;
