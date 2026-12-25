import { Router } from "express";

import {
  getMyProfile,
  patchMyProfile,
} from "../controllers/profile.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

router.use(authenticate);

// No password route: passwords are issued and changed by a coordinator alone,
// through PATCH /api/users/:id. There is deliberately no self-service path.
router.get("/", getMyProfile);
// A teacher's own record is maintained for them: their name, email and phone
// are what a coordinator entered, so they read them here but do not edit them.
router.patch("/", requireRole("coordinator", "supervisor"), patchMyProfile);

export default router;
