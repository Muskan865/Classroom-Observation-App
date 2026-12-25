import process from "node:process";
import jwt from "jsonwebtoken";
import type { SignOptions, VerifyOptions } from "jsonwebtoken";
import type { UserPayload } from "../types/user.js";

const jwtExpiry = (process.env['JWT_EXPIRY'] || "7d") as string;

const jwtSecret: string = (() => {
  const secret = process.env['JWT_SECRET'];
  if (!secret) {
    throw new Error("JWT_SECRET is not set. Add it to your .env file.");
  }
  return secret;
})();

export function generateToken(
  payload: UserPayload,
  options?: SignOptions,
): string {
  const defaultOptions: SignOptions = {
    expiresIn: jwtExpiry as any,
    ...options,
  };
  return jwt.sign(payload, jwtSecret, defaultOptions);
}

export function verifyToken(
  token: string,
  options?: VerifyOptions,
): UserPayload {
  try {
    const decoded = jwt.verify(token, jwtSecret, options);
    return decoded as UserPayload;
  } catch (error) {
    throw new Error("Invalid or expired token");
  }
}

