import { Router } from "express";

import { getObserverDashboard } from "../controllers/observerDashboard.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

// "Observer" is the product wording; the stored role is `supervisor`.
router.use(authenticate, requireRole("supervisor"));

router.get("/", getObserverDashboard);

export default router;
