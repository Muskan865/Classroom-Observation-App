import type { Request, Response } from "express";

import { buildCoordinatorDashboard } from "../services/coordinatorDashboard.service.js";

export async function getCoordinatorDashboard(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const data = await buildCoordinatorDashboard();

    res.json({
      success: true,
      data,
    });
  } catch (error) {
    console.error("Coordinator dashboard error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load dashboard",
    });
  }
}
