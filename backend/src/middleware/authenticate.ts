import type { Request, Response, NextFunction } from "express";
import { verifyAuth, extractToken, findActiveUser } from "../services/auth.service.js";

export async function authenticate(
  req: Request,
  res: Response,
  next: NextFunction,
): Promise<void> {
  try {
    const authHeader = req.headers.authorization;
    const token = extractToken(authHeader);

    if (!token) {
      res.status(401).json({
        success: false,
        message: "Missing or invalid Authorization header",
      });
      return;
    }

    const payload = verifyAuth(token);
    
    const user = await findActiveUser(payload.id);

    if (!user) {
      res.status(401).json({
        success: false,
        message: "Your account is no longer active. Please sign in again.",
      });
      return;
    }

    req.user = user;
    req.token = token;

    next();
  } catch (error) {
    res.status(401).json({
      success: false,
      message: error instanceof Error ? error.message : "Authentication failed",
    });
  }
}
