import type { Request, Response } from "express";

import {
  createObservationTask,
  deleteObservationTask,
  listAssignmentOptions,
  listObservations,
  updateObservationTask,
} from "../services/observationTask.service.js";
import {
  OBSERVATION_STATUSES,
  type ObservationStatus,
} from "../types/observationStatus.js";
import { isUuid } from "../utils/uuid.util.js";

function readQueryString(value: unknown): string | undefined {
  return typeof value === "string" && value.trim() !== "" ? value : undefined;
}

export async function getObservations(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const status = readQueryString(req.query["status"]);
    if (status && !OBSERVATION_STATUSES.includes(status as ObservationStatus)) {
      res.status(400).json({
        success: false,
        message: `status must be one of ${OBSERVATION_STATUSES.join(", ")}`,
      });
      return;
    }

    const search = readQueryString(req.query["search"]);
    const branchId = readQueryString(req.query["branchId"]);

    const observations = await listObservations({
      ...(search ? { search } : {}),
      ...(branchId ? { branchId } : {}),
      ...(status ? { status: status as ObservationStatus } : {}),
    });

    res.json({
      success: true,
      data: { observations, total: observations.length },
    });
  } catch (error) {
    console.error("List observations error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load observations",
    });
  }
}

export async function getAssignmentOptions(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const data = await listAssignmentOptions();
    res.json({ success: true, data });
  } catch (error) {
    console.error("Assignment options error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load assignment options",
    });
  }
}

export async function postObservationTask(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const { classAssignmentId, observerId, dueDate } = req.body ?? {};

    const result = await createObservationTask(
      { classAssignmentId, observerId, dueDate },
      req.user!.id,
    );

    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.status(201).json({
      success: true,
      message: "Observation assigned",
      data: { task: result.task },
    });
  } catch (error) {
    console.error("Create observation task error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to create the assignment",
    });
  }
}

export async function patchObservationTask(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(404).json({ success: false, message: "Assignment not found" });
      return;
    }

    const { observerId, dueDate } = req.body ?? {};

    const result = await updateObservationTask(id, { observerId, dueDate });

    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.json({
      success: true,
      message: "Assignment updated",
      data: { task: result.task },
    });
  } catch (error) {
    console.error("Update observation task error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to update the assignment",
    });
  }
}

export async function removeObservationTask(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(404).json({ success: false, message: "Assignment not found" });
      return;
    }

    const result = await deleteObservationTask(id);

    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.json({ success: true, message: "Assignment removed" });
  } catch (error) {
    console.error("Delete observation task error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to remove the assignment",
    });
  }
}
