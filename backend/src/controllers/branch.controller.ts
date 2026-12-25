import type { Request, Response } from "express";

import {
  listBranches,
  listCampusClasses,
} from "../services/branch.service.js";
import { isUuid } from "../utils/uuid.util.js";

export async function getBranches(req: Request, res: Response): Promise<void> {
  try {
    const branches = await listBranches();
    res.json({ success: true, data: { branches } });
  } catch (error) {
    console.error("List branches error:", error);
    res.status(500).json({ success: false, message: "Failed to load campuses" });
  }
}

/** The classes a campus offers — what the user form needs before a teacher
 *  exists to hang them off. */
export async function getBranchClasses(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(404).json({ success: false, message: "Campus not found" });
      return;
    }

    const classes = await listCampusClasses(id);
    res.json({ success: true, data: { classes } });
  } catch (error) {
    console.error("List campus classes error:", error);
    res.status(500).json({ success: false, message: "Failed to load the classes" });
  }
}
