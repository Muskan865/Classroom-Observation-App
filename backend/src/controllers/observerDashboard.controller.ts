import type { Request, Response } from "express";

import { buildObserverDashboard } from "../services/observerDashboard.service.js";

export async function getObserverDashboard(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const data = await buildObserverDashboard(req.user!.id);

    res.json({
      success: true,
      data,
    });
  } catch (error) {
    console.error("Observer dashboard error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load dashboard",
    });
  }
}
