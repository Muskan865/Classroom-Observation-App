import { Router } from "express";
import { requireRole } from "../middleware/requireRole.js";
import { register, login, logout, refresh, me } from "../controllers/auth.controller.js";
import { authenticate } from "../middleware/authenticate.js";

const router = Router();

router.post("/register", authenticate, requireRole("coordinator"), register);
router.post("/login", login);
router.get("/me", authenticate, me);
router.post("/logout", authenticate, logout);
router.post("/refresh", authenticate, refresh);

export default router;
