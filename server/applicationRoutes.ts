import { Router } from "express";
import { z } from "zod";
import { and, desc, eq, inArray, sql } from "drizzle-orm";
import { db } from "./db";
import { notifyApplicationReceived, notifyApplicationStatus } from "./notifications";
import { accommodations, applicationEvents, applications, rooms, users } from "@shared/schema";
import { authenticateToken, requireLandlord, type AuthRequest } from "./auth";
import { applicantSummary, isPubliclyVisible } from "./listingPrivacy";
import { positiveIntParam } from "./params";
import { syncRoomCounts } from "./roomRoutes";

const router = Router();
router.param("id", positiveIntParam);

// Statuses that still count as an open application for duplicate detection.
const ACTIVE_STATUSES = ["pending", "approved"];

const createApplicationSchema = z.object({
  accommodationId: z.coerce.number().int().positive(),
  roomId: z.coerce.number().int().positive().optional(),
  message: z.string().min(1),
  preferredMoveInDate: z.coerce.date(),
  budgetRange: z.string().min(1),
});

// POST /api/applications - the applicant is always the authenticated user
router.post("/applications", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const data = createApplicationSchema.parse(req.body);

    const [accommodation] = await db
      .select()
      .from(accommodations)
      .where(eq(accommodations.id, data.accommodationId))
      .limit(1);
    if (!accommodation || !isPubliclyVisible(accommodation)) {
      return res.status(404).json({ message: "Accommodation not found" });
    }
    if (accommodation.landlordId === req.userId) {
      return res.status(400).json({ message: "You cannot apply to your own listing" });
    }
    if (accommodation.availableRooms < 1) {
      return res.status(409).json({ message: "This listing has no available rooms" });
    }

    // Listings that define rooms are applied to per room; others keep the whole-listing flow.
    const listingRooms = await db
      .select({ id: rooms.id, status: rooms.status })
      .from(rooms)
      .where(eq(rooms.accommodationId, data.accommodationId));
    if (listingRooms.length > 0) {
      if (!data.roomId) {
        return res.status(400).json({ message: "Choose a room to apply for" });
      }
      const room = listingRooms.find((r) => r.id === data.roomId);
      if (!room) return res.status(400).json({ message: "That room does not belong to this listing" });
      if (room.status !== "available") {
        return res.status(409).json({ message: "That room is no longer available" });
      }
    } else if (data.roomId) {
      return res.status(400).json({ message: "This listing has no rooms to choose from" });
    }
    // The check and insert share a transaction with a per-listing/applicant advisory lock
    // so concurrent submissions cannot create duplicates.
    const created = await db.transaction(async (tx) => {
      await tx.execute(
        sql`select pg_advisory_xact_lock(${data.accommodationId}, ${req.userId!})`,
      );
      const [existing] = await tx
        .select({ id: applications.id })
        .from(applications)
        .where(
          and(
            eq(applications.accommodationId, data.accommodationId),
            eq(applications.applicantId, req.userId!),
            inArray(applications.status, ACTIVE_STATUSES),
          ),
        )
        .limit(1);
      if (existing) return null;

      const [row] = await tx
        .insert(applications)
        .values({ ...data, applicantId: req.userId!, status: "pending" })
        .returning();
      await tx.insert(applicationEvents).values({
        applicationId: row.id,
        actorId: req.userId!,
        fromStatus: null,
        toStatus: "pending",
      });
      return row;
    });

    if (!created) {
      return res.status(409).json({ message: "You already have an active application for this listing" });
    }

    notifyApplicationReceived(created.id);
    res.status(201).json(created);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ message: "Invalid application data", errors: error.errors });
    }
    console.error("Create application error:", error);
    res.status(500).json({ message: "Failed to create application" });
  }
});

// GET /api/accommodations/:id/applications
// Listing owner (or admin) sees all applications; anyone else sees only their own.
router.get("/accommodations/:id/applications", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const accommodationId = parseInt(req.params.id);
    if (Number.isNaN(accommodationId)) {
      return res.status(400).json({ message: "Invalid accommodation id" });
    }

    const [accommodation] = await db
      .select({ landlordId: accommodations.landlordId })
      .from(accommodations)
      .where(eq(accommodations.id, accommodationId))
      .limit(1);
    if (!accommodation) {
      return res.status(404).json({ message: "Accommodation not found" });
    }

    const canSeeAll = accommodation.landlordId === req.userId || req.userType === "admin";
    const where = canSeeAll
      ? eq(applications.accommodationId, accommodationId)
      : and(eq(applications.accommodationId, accommodationId), eq(applications.applicantId, req.userId!));

    const rows = await db
      .select({ application: applications, applicant: users })
      .from(applications)
      .innerJoin(users, eq(applications.applicantId, users.id))
      .where(where)
      .orderBy(desc(applications.createdAt));

    res.json(
      rows.map(({ application, applicant }) => ({
        ...application,
        applicant: applicantSummary(applicant),
      })),
    );
  } catch (error) {
    console.error("Fetch applications error:", error);
    res.status(500).json({ message: "Failed to fetch applications" });
  }
});

// GET /api/applications/mine - the authenticated user's own applications
router.get("/applications/mine", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const rows = await db
      .select({
        application: applications,
        listing: {
          id: accommodations.id,
          title: accommodations.title,
          area: accommodations.area,
          city: accommodations.city,
          monthlyRent: accommodations.monthlyRent,
          images: accommodations.images,
        },
      })
      .from(applications)
      .innerJoin(accommodations, eq(applications.accommodationId, accommodations.id))
      .where(eq(applications.applicantId, req.userId!))
      .orderBy(desc(applications.createdAt));
    res.json(rows.map(({ application, listing }) => ({ ...application, accommodation: listing })));
  } catch (error) {
    console.error("Fetch my applications error:", error);
    res.status(500).json({ message: "Failed to fetch applications" });
  }
});

// GET /api/landlord/summary - per-listing counts and totals for the landlord dashboard
router.get("/landlord/summary", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const listings = await db.select({
      id: accommodations.id,
      title: accommodations.title,
      status: accommodations.status,
      listingStatus: accommodations.listingStatus,
      viewCount: accommodations.viewCount,
    }).from(accommodations)
      .where(and(eq(accommodations.landlordId, req.userId!), eq(accommodations.isActive, true)));
    const ids = listings.map(l => l.id);

    const appCounts = ids.length ? await db
      .select({ accommodationId: applications.accommodationId, status: applications.status, n: sql<number>`count(*)::int` })
      .from(applications)
      .where(inArray(applications.accommodationId, ids))
      .groupBy(applications.accommodationId, applications.status) : [];
    const roomCounts = ids.length ? await db
      .select({ accommodationId: rooms.accommodationId, status: rooms.status, n: sql<number>`count(*)::int` })
      .from(rooms)
      .where(inArray(rooms.accommodationId, ids))
      .groupBy(rooms.accommodationId, rooms.status) : [];

    const tally = (rows: { accommodationId: number; status: string; n: number }[], id: number) =>
      Object.fromEntries(rows.filter(r => r.accommodationId === id).map(r => [r.status, r.n]));

    const perListing = listings.map(l => ({
      ...l,
      viewCount: l.viewCount ?? 0,
      applications: tally(appCounts, l.id),
      rooms: tally(roomCounts, l.id),
    }));
    const sum = (pick: (l: (typeof perListing)[number]) => number) => perListing.reduce((t, l) => t + pick(l), 0);
    res.json({
      totals: {
        listings: perListing.length,
        pendingApplications: sum(l => l.applications.pending ?? 0),
        approvedApplications: sum(l => l.applications.approved ?? 0),
        availableRooms: sum(l => l.rooms.available ?? 0),
        reservedRooms: sum(l => l.rooms.reserved ?? 0),
        occupiedRooms: sum(l => l.rooms.occupied ?? 0),
        views: sum(l => l.viewCount),
      },
      listings: perListing,
    });
  } catch (error) {
    console.error("Landlord summary error:", error);
    res.status(500).json({ message: "Failed to load dashboard summary" });
  }
});

// Allowed transitions per actor. Anything else is rejected with 409.
const LANDLORD_TRANSITIONS: Record<string, string[]> = { pending: ["approved", "rejected"] };
const APPLICANT_TRANSITIONS: Record<string, string[]> = { pending: ["cancelled"], approved: ["cancelled"] };

const statusSchema = z.object({
  status: z.enum(["approved", "rejected", "cancelled"]),
  reason: z.string().trim().max(500).optional(),
});

// PATCH /api/applications/:id/status
// The listing owner (or admin) approves/rejects a pending application; the applicant may cancel.
router.patch("/applications/:id/status", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const applicationId = parseInt(req.params.id);
    if (Number.isNaN(applicationId)) {
      return res.status(400).json({ message: "Invalid application id" });
    }
    const { status, reason } = statusSchema.parse(req.body);

    const result = await db.transaction(async (tx) => {
      const [row] = await tx
        .select({ application: applications, landlordId: accommodations.landlordId, availableRooms: accommodations.availableRooms })
        .from(applications)
        .innerJoin(accommodations, eq(applications.accommodationId, accommodations.id))
        .where(eq(applications.id, applicationId))
        .for("update", { of: applications })
        .limit(1);

      const isApplicant = !!row && row.application.applicantId === req.userId;
      const isOwner = !!row && (row.landlordId === req.userId || req.userType === "admin");
      if (!row || (!isApplicant && !isOwner)) return { code: 404 as const };

      const transitions = isOwner && status !== "cancelled" ? LANDLORD_TRANSITIONS : isApplicant ? APPLICANT_TRANSITIONS : {};
      const from = row.application.status;
      if (!(transitions[from] ?? []).includes(status)) {
        return { code: 409 as const, message: `Cannot change an application from ${from} to ${status}` };
      }
      if (status === "approved" && row.availableRooms < 1) {
        return { code: 409 as const, message: "This listing has no available rooms" };
      }

      const roomId = row.application.roomId;
      if (roomId && status === "approved") {
        const [reserved] = await tx
          .update(rooms)
          .set({ status: "reserved", updatedAt: new Date() })
          .where(and(eq(rooms.id, roomId), eq(rooms.status, "available")))
          .returning({ id: rooms.id });
        if (!reserved) {
          return { code: 409 as const, message: "That room is no longer available" };
        }
      }

      const [updated] = await tx
        .update(applications)
        .set({
          status,
          rejectionReason: status === "rejected" ? reason ?? null : row.application.rejectionReason,
          viewedByLandlord: isOwner ? true : row.application.viewedByLandlord,
          updatedAt: new Date(),
        })
        .where(eq(applications.id, applicationId))
        .returning();
      await tx.insert(applicationEvents).values({
        applicationId,
        actorId: req.userId!,
        fromStatus: from,
        toStatus: status,
        reason: reason ?? null,
      });
      if (roomId) {
        if (from === "approved" && (status === "cancelled" || status === "rejected")) {
          await tx
            .update(rooms)
            .set({ status: "available", updatedAt: new Date() })
            .where(and(eq(rooms.id, roomId), eq(rooms.status, "reserved")));
        }
        await syncRoomCounts(tx, row.application.accommodationId);
      }
      return { code: 200 as const, updated };
    });

    if (result.code === 404) return res.status(404).json({ message: "Application not found" });
    if (result.code === 409) return res.status(409).json({ message: result.message });
    notifyApplicationStatus(applicationId, status, req.userId!);
    res.json(result.updated);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ message: "Invalid status update", errors: error.errors });
    }
    console.error("Update application status error:", error);
    res.status(500).json({ message: "Failed to update application" });
  }
});

export default router;
