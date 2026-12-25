import { Router } from "express";

import {
  getUserClasses,
  getUsers,
  patchUser,
  postUser,
  putUserClasses,
  removeUser,
} from "../controllers/userManagement.controller.js";
import { authenticate } from "../middleware/authenticate.js";
import { requireRole } from "../middleware/requireRole.js";

const router = Router();

router.use(authenticate, requireRole("coordinator"));

router.get("/", getUsers);
router.post("/", postUser);
router.patch("/:id", patchUser);
router.delete("/:id", removeUser);

// Which classes a teacher holds. The only write path there is — before this,
// `class_assignments` rows could only be created by a seed script.
router.get("/:id/classes", getUserClasses);
router.put("/:id/classes", putUserClasses);

export default router;
