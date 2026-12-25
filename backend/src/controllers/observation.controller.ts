import type { Request, Response } from "express";

import {
  createObservation,
  deleteObservation,
  getObservation,
  listClassObservations,
  listObservableClasses,
  submitObservation,
  updateObservation,
} from "../services/observation.service.js";
import { isUuid } from "../utils/uuid.util.js";

function readObservationId(req: Request, res: Response): string | null {
  const id = req.params["id"];
  if (!isUuid(id)) {
    res.status(404).json({ success: false, message: "Observation not found" });
    return null;
  }
  return id;
}

/** Same guard, worded for the other resource so the 404 does not mislead. */
function readClassAssignmentId(req: Request, res: Response): string | null {
  const id = req.params["classAssignmentId"];
  if (!isUuid(id)) {
    res
      .status(404)
      .json({ success: false, message: "Class assignment not found" });
    return null;
  }
  return id;
}

export async function postObservation(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const result = await createObservation(req.user!.id, req.body ?? {});

    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.status(201).json({
      success: true,
      message: "Observation started",
      data: { observation: result.data },
    });
  } catch (error) {
    console.error("Create observation error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to start the observation",
    });
  }
}

export async function getObservationDetail(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readObservationId(req, res);
    if (!id) return;

    const result = await getObservation(req.user!.id, id);
    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.json({ success: true, data: { observation: result.data } });
  } catch (error) {
    console.error("Observation detail error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load the observation",
    });
  }
}

export async function getClassObservations(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readClassAssignmentId(req, res);
    if (!id) return;

    const result = await listClassObservations(req.user!.id, id);
    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.json({
      success: true,
      data: {
        ...result.data,
        total: result.data.observations.length,
      },
    });
  } catch (error) {
    console.error("Class observation history error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load the observation history",
    });
  }
}

export async function getObservableClasses(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const classes = await listObservableClasses(req.user!.id);

    res.json({
      success: true,
      data: { classes, total: classes.length },
    });
  } catch (error) {
    console.error("Observable classes error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load the classes you can observe",
    });
  }
}

export async function removeObservation(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readObservationId(req, res);
    if (!id) return;

    const result = await deleteObservation(req.user!.id, id);
    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    // The task id comes back so a caller holding one knows it has reverted to
    // not-started rather than disappeared with the write-up.
    res.json({
      success: true,
      message: "Observation deleted",
      data: result.data,
    });
  } catch (error) {
    console.error("Delete observation error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to delete the observation",
    });
  }
}

export async function patchObservation(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readObservationId(req, res);
    if (!id) return;

    const result = await updateObservation(req.user!.id, id, req.body ?? {});
    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.json({
      success: true,
      message: "Draft saved",
      data: { observation: result.data },
    });
  } catch (error) {
    console.error("Save draft error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to save the draft",
    });
  }
}

export async function postSubmission(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readObservationId(req, res);
    if (!id) return;

    const result = await submitObservation(req.user!.id, id, req.body ?? {});
    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    // The submitted observation comes back so the screen can re-render from
    // one round trip rather than following up with a read.
    res.json({
      success: true,
      message: "Observation submitted",
      data: { observation: result.data },
    });
  } catch (error) {
    console.error("Submit observation error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to submit the observation",
    });
  }
}
