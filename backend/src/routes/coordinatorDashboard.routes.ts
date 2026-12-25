import { Router } from "express";

import { getCoordinatorDashboard } from "../controllers/coordinatorDashboard.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

router.use(authenticate, requireRole("coordinator"));

router.get("/", getCoordinatorDashboard);

export default router;
