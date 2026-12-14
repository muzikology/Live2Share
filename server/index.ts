import express, { type Request, Response, NextFunction } from "express";
import helmet from "helmet";
import cors from "cors";
import rateLimit from "express-rate-limit";
import { registerRoutes } from "./routes";
import { createWebhookRouter } from "./email/webhooks";
import { getEmailProvider } from "./email/service";
import { db } from "./db";
import { sql } from "drizzle-orm";
import * as dotenv from "dotenv";

// Load environment variables
dotenv.config();

function log(message: string, source = "express") {
  const formattedTime = new Date().toLocaleTimeString("en-US", {
    hour: "numeric",
    minute: "2-digit",
    second: "2-digit",
    hour12: true,
  });

  console.log(`${formattedTime} [${source}] ${message}`);
}

const app = express();

console.log(`NODE_ENV: ${process.env.NODE_ENV}`);
// JSON API only: helmet's defaults (including a restrictive CSP) are appropriate.
app.use(helmet());
// The mobile app does not use CORS. Cross-origin browser access is only enabled for
// explicitly listed origins in production; development stays open.
const allowedOrigins = process.env.ALLOWED_ORIGINS?.split(",").map((o) => o.trim()).filter(Boolean);
app.use(cors({
  origin: allowedOrigins?.length ? allowedOrigins : process.env.NODE_ENV === "production" ? false : "*",
  credentials: true,
}));

// Provider webhooks need the raw body for signature checks, so they are mounted before the JSON
// parser and are authenticated by signature rather than rate limited by IP.
app.use("/api/webhooks/resend", createWebhookRouter());

// Rate limiting
const limiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: process.env.NODE_ENV === "production" ? 100 : 1000, // relaxed outside production for manual testing
  message: "Too many requests from this IP, please try again later.",
});

app.use("/api/", limiter);

// Auth rate limiting (stricter)
const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: process.env.NODE_ENV === "production" ? 5 : 100, // relaxed outside production so test suites can run
  message: "Too many authentication attempts, please try again later.",
});

app.use("/api/auth/login", authLimiter);
app.use("/api/auth/register", authLimiter);

app.use(express.json());
app.use(express.urlencoded({ extended: false }));

app.use((req, res, next) => {
  const start = Date.now();
  const path = req.path;
  res.on("finish", () => {
    const duration = Date.now() - start;
    if (path.startsWith("/api")) {
      log(`${req.method} ${path} ${res.statusCode} in ${duration}ms`);
    }
  });

  next();
});

(async () => {
  // Liveness/readiness probe for the host's health checks. No auth, no data exposed.
  app.get("/api/health", async (_req, res) => {
    try {
      await db.execute(sql`select 1`);
      res.json({ status: "ok" });
    } catch (error) {
      console.error("Health check failed:", error);
      res.status(503).json({ status: "unavailable" });
    }
  });

  // Fail fast on a misconfigured email provider (for example Resend without a key) instead of
  // discovering it when the first user tries to verify their address.
  getEmailProvider();

  const server = await registerRoutes(app);

  app.use((err: any, req: Request, res: Response, next: NextFunction) => {
    if (res.headersSent) return next(err);

    // Malformed JSON and oversized bodies are client errors, not server faults.
    const status = err.type === "entity.parse.failed" ? 400 : err.status || err.statusCode || 500;
    if (status >= 500) {
      console.error(`Unhandled error on ${req.method} ${req.path}:`, err);
    }
    const message = status >= 500 && process.env.NODE_ENV === "production"
      ? "Internal Server Error"
      : status === 400 && err.type === "entity.parse.failed"
        ? "Invalid JSON body"
        : err.message || "Internal Server Error";

    res.status(status).json({ message });
  });

  // Defaults to 5000, matching the mobile app's base URL.
  const port = Number(process.env.PORT) || 5000;
  server.listen({
    port,
    host: "0.0.0.0",
  }, () => {
    log(`serving on port ${port}`);
  });
})();
