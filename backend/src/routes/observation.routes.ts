import { Router } from "express";

import {
  getClassObservations,
  getObservableClasses,
  getObservationDetail,
  patchObservation,
  postObservation,
  postSubmission,
  removeObservation,
} from "../controllers/observation.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

// The write side belongs to the observer alone. Teachers reach their own
// observations through /api/dashboard/teacher, which is read-only to them.
router.use(authenticate, requireRole("supervisor"));

router.post("/", postObservation);
// Both of these are two segments, so neither collides with the single-segment
// `/:id` routes below whichever order they are registered in.
router.get("/classes", getObservableClasses);
router.get("/class/:classAssignmentId", getClassObservations);
// `:id` is an observations.id — a task id is only used to start one.
router.get("/:id", getObservationDetail);
router.patch("/:id", patchObservation);
router.delete("/:id", removeObservation);
router.post("/:id/submit", postSubmission);

export default router;
