export interface UserPayload {
  id: string;
  email: string;
  role: "coordinator" | "supervisor" | "teacher";
}

declare global {
  namespace Express {
    interface Request {
      user?: UserPayload;
      token?: string;
    }
  }
}