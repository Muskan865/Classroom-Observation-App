import { Router } from "express";

import {
  getAssignmentOptions,
  getObservations,
  patchObservationTask,
  postObservationTask,
  removeObservationTask,
} from "../controllers/observationTask.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

router.use(authenticate);

router.get("/", requireRole("coordinator"), getObservations);
router.get("/options", requireRole("coordinator"), getAssignmentOptions);
router.post("/", requireRole("coordinator"), postObservationTask);
router.patch("/:id", requireRole("coordinator"), patchObservationTask);
router.delete("/:id", requireRole("coordinator"), removeObservationTask);

export default router;
