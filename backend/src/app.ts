import express, { type Request, type Response, type NextFunction } from "express";
import authRoutes from "./routes/auth.routes.js";
import branchRoutes from "./routes/branch.routes.js";
import coordinatorDashboardRoutes from "./routes/coordinatorDashboard.routes.js";
import notificationRoutes from "./routes/notification.routes.js";
import observationRoutes from "./routes/observation.routes.js";
import observationTaskRoutes from "./routes/observationTask.routes.js";
import observerDashboardRoutes from "./routes/observerDashboard.routes.js";
import profileRoutes from "./routes/profile.routes.js";
import teacherDashboardRoutes from "./routes/teacherDashboard.routes.js";
import userManagementRoutes from "./routes/userManagement.routes.js";

const app = express();

// Middleware
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// CORS middleware
app.use((req: Request, res: Response, next: NextFunction) => {
  res.header("Access-Control-Allow-Origin", "*");
  res.header("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, PATCH, OPTIONS");
  res.header("Access-Control-Allow-Headers", "Origin, X-Requested-With, Content-Type, Accept, Authorization");
  
  if (req.method === "OPTIONS") {
    res.sendStatus(200);
    return;
  }
  
  next();
});

// Routes
app.use("/api/auth", authRoutes);
app.use("/api/dashboard/coordinator", coordinatorDashboardRoutes);
app.use("/api/dashboard/teacher", teacherDashboardRoutes);
app.use("/api/dashboard/observer", observerDashboardRoutes);
app.use("/api/observation-tasks", observationTaskRoutes);
app.use("/api/observations", observationRoutes);
app.use("/api/users", userManagementRoutes);
app.use("/api/branches", branchRoutes);
app.use("/api/notifications", notificationRoutes);
app.use("/api/profile", profileRoutes);

// Health check
app.get("/health", (req: Request, res: Response) => {
  res.json({ status: "ok", timestamp: new Date().toISOString() });
});

// 404 handler
app.use((req: Request, res: Response) => {
  res.status(404).json({
    success: false,
    message: `Route ${req.method} ${req.url} not found`,
  });
});

// Error handling middleware
app.use((err: Error, req: Request, res: Response, next: NextFunction) => {
  console.error("Error:", err.message);
  console.error("Stack:", err.stack);
  
  res.status(500).json({
    success: false,
    message: "Internal server error",
    error: process.env.NODE_ENV === "development" ? err.message : undefined,
  });
});

export default app;