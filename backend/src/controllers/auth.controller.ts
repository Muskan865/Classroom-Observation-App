import type { Request, Response } from "express";
import bcrypt from "bcryptjs";
import { db } from "../db/index.js";
import { users } from "../db/schema/users.schema.js";
import { eq } from "drizzle-orm";
import { createUser } from "../services/userManagement.service.js";
import { generateToken } from "../utils/jwt.service.js";
import type { UserPayload } from "../types/user.js";

/**
 * Coordinator-only account creation, kept as an alias of `POST /api/users`.
 *
 * It delegates rather than inserting a row of its own: a second door with its
 * own validation is how a teacher could be created here with no classes, no
 * campus and an unchecked email, while the same request to `/api/users` was
 * refused.
 */
export async function register(req: Request, res: Response): Promise<void> {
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

    const payload: UserPayload = {
      id: result.data.id,
      email: result.data.email,
      role: result.data.role,
    };

    res.status(201).json({
      success: true,
      message: "User registered successfully",
      data: { token: generateToken(payload), user: result.data },
    });
  } catch (error) {
    console.error("Register error:", error);
    res.status(500).json({ success: false, message: "Failed to create the user" });
  }
}

export async function login(req: Request, res: Response): Promise<void> {
  try {
    const { email, password } = req.body;

    if (!email || !password) {
      res.status(400).json({
        success: false,
        message: "Email and password are required",
      });
      return;
    }

    // Find user by email
    const [user] = await db
      .select()
      .from(users)
      .where(eq(users.email, email))
      .limit(1);

    if (!user) {
      res.status(401).json({
        success: false,
        message: "Invalid email or password",
      });
      return;
    }

    // Check if user is active
    if (!user.isActive) {
      res.status(403).json({
        success: false,
        message: "Account is inactive. Please contact administrator",
      });
      return;
    }

    // Verify password
    const isPasswordValid = await bcrypt.compare(password, user.passwordHash);

    if (!isPasswordValid) {
      res.status(401).json({
        success: false,
        message: "Invalid email or password",
      });
      return;
    }

    // Generate token
    const payload: UserPayload = {
      id: user.id,
      email: user.email,
      role: user.role,
    };

    const token = generateToken(payload);

    res.json({
      success: true,
      message: "Login successful",
      data: {
        token,
        user: {
          id: user.id,
          name: user.name,
          email: user.email,
          role: user.role,
          branchId: user.branchId,
        },
      },
    });
  } catch (error) {
    console.error("Login error:", error);
    res.status(500).json({
      success: false,
      message: "Internal server error during login",
    });
  }
}

export async function logout(req: Request, res: Response): Promise<void> {
  try {
    res.json({
      success: true,
      message: "Logout successful",
    });
  } catch (error) {
    console.error("Logout error:", error);
    res.status(500).json({
      success: false,
      message: "Internal server error during logout",
    });
  }
}

// Used by the client on startup to check a stored token is still valid
// and to get fresh user data (role/branch may have changed since login).
export async function me(req: Request, res: Response): Promise<void> {
  try {
    const [user] = await db
      .select({
        id: users.id,
        name: users.name,
        email: users.email,
        role: users.role,
        branchId: users.branchId,
        isActive: users.isActive,
      })
      .from(users)
      .where(eq(users.id, req.user!.id))
      .limit(1);

    if (!user || !user.isActive) {
      res.status(401).json({ success: false, message: "User no longer active" });
      return;
    }

    const { isActive, ...safeUser } = user;
    res.json({ success: true, data: { user: safeUser } });
  } catch (error) {
    console.error("Me error:", error);
    res.status(500).json({ success: false, message: "Internal server error" });
  }
}

export async function refresh(req: Request, res: Response): Promise<void> {
  try {
    if (!req.user) {
      res.status(401).json({
        success: false,
        message: "Unauthorized",
      });
      return;
    }

    const newToken = generateToken(req.user);

    res.json({
      success: true,
      message: "Token refreshed successfully",
      data: {
        token: newToken,
      },
    });
  } catch (error) {
    console.error("Token refresh error:", error);
    res.status(500).json({
      success: false,
      message: "Internal server error during token refresh",
    });
  }
}
