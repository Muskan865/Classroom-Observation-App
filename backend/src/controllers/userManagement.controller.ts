import type { Request, Response } from "express";

import {
  createUser,
  deleteUser,
  isRole,
  listTeacherClasses,
  listUsers,
  setTeacherClasses,
  updateUser,
} from "../services/userManagement.service.js";
import { isUuid } from "../utils/uuid.util.js";

export async function getUsers(req: Request, res: Response): Promise<void> {
  try {
    const role = req.query["role"];
    if (role !== undefined && !isRole(role)) {
      res.status(400).json({
        success: false,
        message: "role must be coordinator, supervisor or teacher",
      });
      return;
    }

    const users = await listUsers({
      ...(role ? { role } : {}),
      includeInactive: req.query["includeInactive"] === "true",
    });

    res.json({ success: true, data: { users } });
  } catch (error) {
    console.error("List users error:", error);
    res.status(500).json({ success: false, message: "Failed to load users" });
  }
}

export async function postUser(req: Request, res: Response): Promise<void> {
  try {
    const { name, email, password, phone, role, branchId, classIds } =
      req.body ?? {};

    const result = await createUser({
      name,
      email,
      password,
      phone,
      role,
      branchId,
      classIds,
    });

    if (!result.ok) {
      res.status(result.status).json({ success: false, message: result.message });
      return;
    }

    res.status(201).json({
      success: true,
      message: "User created",
      data: { user: result.data },
    });
  } catch (error) {
    console.error("Create user error:", error);
    res.status(500).json({ success: false, message: "Failed to create the user" });
  }
}

export async function patchUser(req: Request, res: Response): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(404).json({ success: false, message: "User not found" });
      return;
    }

    const result = await updateUser(id, req.body ?? {});

    if (!result.ok) {
      res.status(result.status).json({ success: false, message: result.message });
      return;
    }

    res.json({
      success: true,
      message: "User updated",
      data: { user: result.data },
    });
  } catch (error) {
    console.error("Update user error:", error);
    res.status(500).json({ success: false, message: "Failed to update the user" });
  }
}

export async function removeUser(req: Request, res: Response): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(404).json({ success: false, message: "User not found" });
      return;
    }

    if (id === req.user?.id) {
      res.status(409).json({
        success: false,
        message: "You cannot delete your own account",
      });
      return;
    }

    const result = await deleteUser(id);

    if (!result.ok) {
      res.status(result.status).json({ success: false, message: result.message });
      return;
    }

    res.json({
      success: true,
      message: result.data.message,
      data: result.data,
    });
  } catch (error) {
    console.error("Delete user error:", error);
    res.status(500).json({ success: false, message: "Failed to delete the user" });
  }
}

export async function getUserClasses(req: Request, res: Response): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(404).json({ success: false, message: "User not found" });
      return;
    }

    const result = await listTeacherClasses(id);

    if (!result.ok) {
      res.status(result.status).json({ success: false, message: result.message });
      return;
    }

    res.json({ success: true, data: { classes: result.data } });
  } catch (error) {
    console.error("List teacher classes error:", error);
    res.status(500).json({ success: false, message: "Failed to load the classes" });
  }
}

export async function putUserClasses(req: Request, res: Response): Promise<void> {
  try {
    const id = req.params["id"];
    if (!isUuid(id)) {
      res.status(404).json({ success: false, message: "User not found" });
      return;
    }

    const result = await setTeacherClasses(id, req.body?.classIds);

    if (!result.ok) {
      res.status(result.status).json({ success: false, message: result.message });
      return;
    }

    res.json({
      success: true,
      message: "Classes updated",
      data: { classes: result.data },
    });
  } catch (error) {
    console.error("Set teacher classes error:", error);
    res.status(500).json({ success: false, message: "Failed to update the classes" });
  }
}
