import type { Request, Response } from "express";

import {
  acknowledgeObservation,
  addTeacherComment,
  buildTeacherDashboard,
  getTeacherObservationDetail,
  isTeacherVisibleStatus,
  listTeacherObservations,
} from "../services/teacherDashboard.service.js";

function readQueryString(value: unknown): string | undefined {
  return typeof value === "string" && value.trim() !== "" ? value : undefined;
}

const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** A malformed id would otherwise reach Postgres and come back as a 500. */
function readObservationId(req: Request, res: Response): string | null {
  const id = req.params["id"];
  if (typeof id !== "string" || !UUID.test(id)) {
    res.status(404).json({ success: false, message: "Observation not found" });
    return null;
  }
  return id;
}

export async function getTeacherDashboard(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const data = await buildTeacherDashboard(req.user!.id);

    res.json({
      success: true,
      data,
    });
  } catch (error) {
    console.error("Teacher dashboard error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load dashboard",
    });
  }
}

export async function getTeacherObservations(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const raw = readQueryString(req.query["status"]);
    // Draft and not-started are deliberately not filterable: they are never
    // returned to a teacher, so accepting them would only ever mean an empty
    // list dressed up as a valid filter.
    if (raw !== undefined && !isTeacherVisibleStatus(raw)) {
      res.status(400).json({
        success: false,
        message: "status must be one of submitted, acknowledged",
      });
      return;
    }

    const classAssignmentId = readQueryString(req.query["classAssignmentId"]);
    if (classAssignmentId !== undefined && !UUID.test(classAssignmentId)) {
      res.status(400).json({
        success: false,
        message: "classAssignmentId must be a uuid",
      });
      return;
    }

    const observations = await listTeacherObservations(req.user!.id, {
      status: raw,
      classAssignmentId,
    });

    res.json({
      success: true,
      data: { observations, total: observations.length },
    });
  } catch (error) {
    console.error("Teacher observations error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load observations",
    });
  }
}

export async function getTeacherObservation(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readObservationId(req, res);
    if (!id) return;

    const result = await getTeacherObservationDetail(req.user!.id, id);
    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.json({ success: true, data: { observation: result.data } });
  } catch (error) {
    console.error("Teacher observation detail error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to load the observation",
    });
  }
}

export async function postTeacherComment(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readObservationId(req, res);
    if (!id) return;

    const { content } = req.body ?? {};
    const result = await addTeacherComment(req.user!.id, id, content);

    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    res.status(201).json({
      success: true,
      message: "Comment added",
      data: { comment: result.data },
    });
  } catch (error) {
    console.error("Teacher comment error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to save the comment",
    });
  }
}

export async function postAcknowledgement(
  req: Request,
  res: Response,
): Promise<void> {
  try {
    const id = readObservationId(req, res);
    if (!id) return;

    const { response } = req.body ?? {};
    const result = await acknowledgeObservation(req.user!.id, id, response);

    if (!result.ok) {
      res.status(result.status).json({
        success: false,
        message: result.message,
      });
      return;
    }

    // The refreshed observation comes back so the screen can re-render from
    // one round trip rather than following up with a read.
    res.json({
      success: true,
      message: "Observation acknowledged",
      data: { observation: result.data },
    });
  } catch (error) {
    console.error("Acknowledge observation error:", error);
    res.status(500).json({
      success: false,
      message: "Failed to acknowledge the observation",
    });
  }
}
