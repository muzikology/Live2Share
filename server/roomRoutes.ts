import { Router } from "express";
import { z } from "zod";
import { and, asc, count, eq, sql } from "drizzle-orm";
import { db } from "./db";
import { accommodations, applications, rooms } from "@shared/schema";
import { authenticateToken, optionalAuth, requireLandlord, type AuthRequest } from "./auth";
import { canSeePrivateListingData, isPubliclyVisible } from "./listingPrivacy";
import { positiveIntParam } from "./params";

const router = Router();
router.param("id", positiveIntParam);
router.param("roomId", positiveIntParam);

export const ROOM_STATUSES = ["available", "reserved", "occupied"] as const;

type Executor = Pick<typeof db, "select" | "update">;

// accommodations.totalRooms/availableRooms are a cache of the rooms table for listings that
// define rooms. Call inside the same transaction as any room or room-status change.
export async function syncRoomCounts(tx: Executor, accommodationId: number) {
  const [counts] = await tx
    .select({
      total: count(),
      available: sql<number>`count(*) filter (where ${rooms.status} = 'available')::int`,
    })
    .from(rooms)
    .where(eq(rooms.accommodationId, accommodationId));
  if (counts.total === 0) return;
  await tx
    .update(accommodations)
    .set({ totalRooms: counts.total, availableRooms: counts.available, updatedAt: new Date() })
    .where(eq(accommodations.id, accommodationId));
}

const decimalInput = z
  .union([z.number().nonnegative(), z.string().regex(/^\d+(\.\d+)?$/)])
  .transform((value) => String(value));

const roomFieldsSchema = z.object({
  name: z.string().trim().min(1).max(100),
  monthlyRent: decimalInput,
  deposit: decimalInput.optional(),
  sizeSqm: z.number().int().positive().max(1000).optional(),
  furnished: z.boolean().optional(),
  hasPrivateBathroom: z.boolean().optional(),
  images: z.array(z.string().url()).max(10).optional(),
  status: z.enum(ROOM_STATUSES).optional(),
  availableFrom: z.coerce.date().optional(),
});

async function loadOwnedListing(req: AuthRequest, accommodationId: number) {
  const [listing] = await db.select().from(accommodations).where(eq(accommodations.id, accommodationId)).limit(1);
  if (!listing) return { code: 404 as const };
  if (!canSeePrivateListingData(req, listing)) return { code: 403 as const };
  return { code: 200 as const, listing };
}

// GET /api/accommodations/:id/rooms - public for visible listings
router.get("/:id/rooms", optionalAuth, async (req: AuthRequest, res) => {
  try {
    const accommodationId = parseInt(req.params.id);
    const [listing] = await db.select().from(accommodations).where(eq(accommodations.id, accommodationId)).limit(1);
    if (!listing || (!isPubliclyVisible(listing) && !canSeePrivateListingData(req, listing))) {
      return res.status(404).json({ message: "Accommodation not found" });
    }
    const rows = await db.select().from(rooms).where(eq(rooms.accommodationId, accommodationId)).orderBy(asc(rooms.id));
    res.json(rows);
  } catch (error) {
    console.error("List rooms error:", error);
    res.status(500).json({ message: "Failed to fetch rooms" });
  }
});

// POST /api/accommodations/:id/rooms - owner adds a room
router.post("/:id/rooms", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const accommodationId = parseInt(req.params.id);
    const data = roomFieldsSchema.parse(req.body);
    const owned = await loadOwnedListing(req, accommodationId);
    if (owned.code === 404) return res.status(404).json({ message: "Accommodation not found" });
    if (owned.code === 403) return res.status(403).json({ message: "Not authorized to edit this accommodation" });

    const created = await db.transaction(async (tx) => {
      const [row] = await tx.insert(rooms).values({ ...data, accommodationId }).returning();
      await syncRoomCounts(tx, accommodationId);
      return row;
    });
    res.status(201).json(created);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ message: "Validation error", errors: error.errors });
    }
    console.error("Create room error:", error);
    res.status(500).json({ message: "Failed to create room" });
  }
});

// PUT /api/accommodations/:id/rooms/:roomId - owner updates a room (including its status)
router.put("/:id/rooms/:roomId", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const accommodationId = parseInt(req.params.id);
    const roomId = parseInt(req.params.roomId);
    const changes = roomFieldsSchema.partial().parse(req.body);
    const owned = await loadOwnedListing(req, accommodationId);
    if (owned.code === 404) return res.status(404).json({ message: "Accommodation not found" });
    if (owned.code === 403) return res.status(403).json({ message: "Not authorized to edit this accommodation" });

    const updated = await db.transaction(async (tx) => {
      const [row] = await tx
        .update(rooms)
        .set({ ...changes, updatedAt: new Date() })
        .where(and(eq(rooms.id, roomId), eq(rooms.accommodationId, accommodationId)))
        .returning();
      if (row) await syncRoomCounts(tx, accommodationId);
      return row;
    });
    if (!updated) return res.status(404).json({ message: "Room not found" });
    res.json(updated);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ message: "Validation error", errors: error.errors });
    }
    console.error("Update room error:", error);
    res.status(500).json({ message: "Failed to update room" });
  }
});

// DELETE /api/accommodations/:id/rooms/:roomId - blocked while applications reference the room
router.delete("/:id/rooms/:roomId", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const accommodationId = parseInt(req.params.id);
    const roomId = parseInt(req.params.roomId);
    const owned = await loadOwnedListing(req, accommodationId);
    if (owned.code === 404) return res.status(404).json({ message: "Accommodation not found" });
    if (owned.code === 403) return res.status(403).json({ message: "Not authorized to edit this accommodation" });

    const result = await db.transaction(async (tx) => {
      const [referenced] = await tx
        .select({ n: count() })
        .from(applications)
        .where(eq(applications.roomId, roomId));
      if (referenced.n > 0) return "in_use" as const;
      const deleted = await tx
        .delete(rooms)
        .where(and(eq(rooms.id, roomId), eq(rooms.accommodationId, accommodationId)))
        .returning({ id: rooms.id });
      if (deleted.length === 0) return "missing" as const;
      await syncRoomCounts(tx, accommodationId);
      return "ok" as const;
    });
    if (result === "missing") return res.status(404).json({ message: "Room not found" });
    if (result === "in_use") {
      return res.status(409).json({ message: "This room has applications. Mark it occupied instead of deleting it." });
    }
    res.status(204).end();
  } catch (error) {
    console.error("Delete room error:", error);
    res.status(500).json({ message: "Failed to delete room" });
  }
});

export default router;
