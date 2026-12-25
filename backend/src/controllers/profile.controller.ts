import type { Request, Response } from "express";

import { getProfile, updateProfile } from "../services/profile.service.js";

export async function getMyProfile(req: Request, res: Response): Promise<void> {
  try {
    const profile = await getProfile(req.user!.id);

    if (!profile) {
      res.status(404).json({ success: false, message: "User not found" });
      return;
    }

    res.json({ success: true, data: { profile } });
  } catch (error) {
    console.error("Get profile error:", error);
    res.status(500).json({ success: false, message: "Failed to load your profile" });
  }
}

export async function patchMyProfile(req: Request, res: Response): Promise<void> {
  try {
    const { name, email, phone } = req.body ?? {};

    const result = await updateProfile(req.user!.id, { name, email, phone });

    if (!result.ok) {
      res.status(result.status).json({ success: false, message: result.message });
      return;
    }

    res.json({
      success: true,
      message: "Profile updated",
      data: { profile: result.data },
    });
  } catch (error) {
    console.error("Update profile error:", error);
    res.status(500).json({ success: false, message: "Failed to update your profile" });
  }
}
