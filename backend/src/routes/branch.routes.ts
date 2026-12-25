import { Router } from "express";

import {
  getBranchClasses,
  getBranches,
} from "../controllers/branch.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

router.get("/", authenticate, getBranches);

// Only the coordinator builds a teacher's load, so only they need this.
router.get(
  "/:id/classes",
  authenticate,
  requireRole("coordinator"),
  getBranchClasses,
);

export default router;
