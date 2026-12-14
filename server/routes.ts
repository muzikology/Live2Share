import express, { type Express } from "express";
import { createServer, type Server } from "http";
import { eq } from "drizzle-orm";
import { db } from "./db";
import { accommodations } from "@shared/schema";

import authRoutes from "./authRoutes";
import userRoutes from "./userRoutes";
import roommateRoutes from "./roommateRoutes";
import accommodationRoutes from "./accommodationRoutes";
import messageRoutes from "./messageRoutes";
import reviewRoutes from "./reviewRoutes";
import adminRoutes from "./adminRoutes";
import applicationRoutes from "./applicationRoutes";
import imageRoutes, { UPLOAD_DIR } from "./imageRoutes";
import roomRoutes from "./roomRoutes";
import moderationRoutes from "./moderationRoutes";
import geocodingRoutes from "./geocoding";
import emailRoutes from "./email/emailRoutes";
import { setupWebSocket } from "./websocket";

export async function registerRoutes(app: Express): Promise<Server> {
  // Uploaded listing images. Served as static files only (no directory listing or dotfiles),
  // and readable cross-origin so the mobile/web clients can render them.
  app.use(
    "/uploads",
    express.static(UPLOAD_DIR, {
      index: false,
      dotfiles: "ignore",
      setHeaders: (res) => {
        res.setHeader("Cross-Origin-Resource-Policy", "cross-origin");
        res.setHeader("Cache-Control", "public, max-age=31536000, immutable");
      },
    }),
  );

  app.use("/api/auth", authRoutes);
  app.use("/api/users", userRoutes);
  app.use("/api/roommates", roommateRoutes);
  app.use("/api/accommodations", accommodationRoutes);
  app.use("/api/accommodations", roomRoutes);
  app.use("/api/accommodations", imageRoutes);
  app.use("/api/messages", messageRoutes);
  app.use("/api/reviews", reviewRoutes);
  app.use("/api/admin", adminRoutes);
  app.use("/api/geo", geocodingRoutes);
  app.use("/api/email", emailRoutes);
  // /api/blocks, /api/reports and /api/admin/(reports|listings|users|moderation-actions)
  app.use("/api", moderationRoutes);

  // POST /api/applications and GET /api/accommodations/:id/applications
  app.use("/api", applicationRoutes);

  // Search suggestions built from active listings (cities, suburbs, provinces, universities)
  app.get("/api/search/suggestions", async (req, res) => {
    try {
      const query = String(req.query.q ?? "").trim().toLowerCase();
      if (!query) {
        return res.json([]);
      }

      const rows = await db
        .select({
          city: accommodations.city,
          area: accommodations.area,
          province: accommodations.province,
          nearbyUniversities: accommodations.nearbyUniversities,
        })
        .from(accommodations)
        .where(eq(accommodations.isActive, true));

      const suggestions = Array.from(
        new Set(
          rows.flatMap((row) => [
            row.city,
            row.area,
            row.province,
            `${row.area}, ${row.city}`,
            ...(row.nearbyUniversities ?? []),
          ]),
        ),
      )
        .filter((suggestion) => suggestion.toLowerCase().includes(query))
        .slice(0, 10);

      res.json(suggestions);
    } catch (error) {
      console.error("Search suggestions error:", error);
      res.status(500).json({ message: "Failed to fetch suggestions" });
    }
  });

  // Unknown API paths are a real 404, never a fall-through to a static page
  app.use("/api", (_req, res) => {
    res.status(404).json({ message: "Not found" });
  });

  const httpServer = createServer(app);

  // Real-time messaging
  setupWebSocket(httpServer);

  return httpServer;
}
