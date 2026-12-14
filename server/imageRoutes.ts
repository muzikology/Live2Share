

import { Router, type NextFunction, type Response } from "express";
import multer from "multer";
import crypto from "crypto";
import fs from "fs";
import path from "path";
import { eq, sql } from "drizzle-orm";
import { db } from "./db";
import { accommodations } from "@shared/schema";
import { authenticateToken, requireLandlord, type AuthRequest } from "./auth";
import { positiveIntParam } from "./params";

export const UPLOAD_DIR = path.resolve(process.env.UPLOAD_DIR || "uploads");

fs.mkdirSync(UPLOAD_DIR, { recursive: true });

const MAX_IMAGE_BYTES = 5 * 1024 * 1024;
const MAX_IMAGES_PER_LISTING = 10;

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAX_IMAGE_BYTES, files: 1 },
}).single("image");

// Detect the real image type from the file's leading bytes; the client-supplied
// mimetype and filename are never trusted.
function detectImageExtension(buf: Buffer): "jpg" | "png" | "webp" | null {
  if (buf.length >= 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return "jpg";
  if (
    buf.length >= 8 &&
    buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
  ) {
    return "png";
  }
  if (
    buf.length >= 12 &&
    buf.subarray(0, 4).toString("ascii") === "RIFF" &&
    buf.subarray(8, 12).toString("ascii") === "WEBP"
  ) {
    return "webp";
  }
  return null;
}

function publicBaseUrl(req: AuthRequest): string {
  const configured = process.env.PUBLIC_BASE_URL?.replace(/\/+$/, "");
  return configured || `${req.protocol}://${req.get("host")}`;
}

const router = Router();
router.param("id", positiveIntParam);

// Only the listing owner (or an admin) may add images; checked before the body is read.
async function requireListingOwner(req: AuthRequest, res: Response, next: NextFunction) {
  try {
    const accommodationId = parseInt(req.params.id);
    if (Number.isNaN(accommodationId)) {
      return res.status(400).json({ message: "Invalid accommodation id" });
    }

    const [accommodation] = await db
      .select({ landlordId: accommodations.landlordId, images: accommodations.images })
      .from(accommodations)
      .where(eq(accommodations.id, accommodationId))
      .limit(1);

    if (!accommodation) {
      return res.status(404).json({ message: "Accommodation not found" });
    }
    if (accommodation.landlordId !== req.userId && req.userType !== "admin") {
      return res.status(403).json({ message: "Not authorized to add images to this accommodation" });
    }
    if ((accommodation.images?.length ?? 0) >= MAX_IMAGES_PER_LISTING) {
      return res
        .status(400)
        .json({ message: `A listing can have at most ${MAX_IMAGES_PER_LISTING} images` });
    }
    next();
  } catch (error) {
    console.error("Image upload authorization error:", error);
    res.status(500).json({ message: "Failed to upload image" });
  }
}

// POST /api/accommodations/:id/images - multipart upload, field name "image"
router.post(
  "/:id/images",
  authenticateToken,
  requireLandlord,
  requireListingOwner,
  (req, res, next) => {
    upload(req, res, (err) => {
      if (err instanceof multer.MulterError) {
        const status = err.code === "LIMIT_FILE_SIZE" ? 413 : 400;
        const message =
          err.code === "LIMIT_FILE_SIZE"
            ? `Image must be ${MAX_IMAGE_BYTES / (1024 * 1024)}MB or smaller`
            : 'Upload a single file in the "image" field';
        return res.status(status).json({ message });
      }
      if (err) return next(err);
      next();
    });
  },
  async (req: AuthRequest, res) => {
    try {
      const file = req.file;
      if (!file) {
        return res.status(400).json({ message: 'No image provided (expected multipart field "image")' });
      }

      const extension = detectImageExtension(file.buffer);
      if (!extension) {
        return res.status(400).json({ message: "Only JPEG, PNG and WebP images are allowed" });
      }

      const accommodationId = parseInt(req.params.id);
      const filename = `${crypto.randomUUID()}.${extension}`;
      await fs.promises.writeFile(path.join(UPLOAD_DIR, filename), file.buffer, { flag: "wx" });

      const url = `${publicBaseUrl(req)}/uploads/${filename}`;
      const [updated] = await db
        .update(accommodations)
        .set({
          images: sql`array_append(coalesce(${accommodations.images}, '{}'::text[]), ${url})`,
          updatedAt: new Date(),
        })
        .where(eq(accommodations.id, accommodationId))
        .returning({ images: accommodations.images });

      res.status(201).json({ url, images: updated.images });
    } catch (error) {
      console.error("Upload accommodation image error:", error);
      res.status(500).json({ message: "Failed to upload image" });
    }
  },
);

export default router;
