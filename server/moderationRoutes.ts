import { Router } from "express";
import { z } from "zod";
import { and, desc, eq, or } from "drizzle-orm";
import { db } from "./db";
import { accommodations, moderationActions, reports, userBlocks, users } from "@shared/schema";
import { authenticateToken, requireAdmin, type AuthRequest } from "./auth";
import { positiveIntParam } from "./params";

const router = Router();
router.param("id", positiveIntParam);
router.param("userId", positiveIntParam);

export const REPORT_REASONS = ["scam", "fake_listing", "inappropriate", "harassment", "safety", "other"] as const;

// True when either user has blocked the other. Used to restrict communication.
export async function isBlockedEitherWay(userA: number, userB: number): Promise<boolean> {
  const [row] = await db
    .select({ id: userBlocks.id })
    .from(userBlocks)
    .where(
      or(
        and(eq(userBlocks.blockerId, userA), eq(userBlocks.blockedId, userB)),
        and(eq(userBlocks.blockerId, userB), eq(userBlocks.blockedId, userA)),
      ),
    )
    .limit(1);
  return Boolean(row);
}

// ---------- Blocks ----------

router.get("/blocks", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const rows = await db
      .select({
        userId: userBlocks.blockedId,
        firstName: users.firstName,
        lastName: users.lastName,
        blockedAt: userBlocks.createdAt,
      })
      .from(userBlocks)
      .innerJoin(users, eq(users.id, userBlocks.blockedId))
      .where(eq(userBlocks.blockerId, req.userId!))
      .orderBy(desc(userBlocks.createdAt));
    res.json(rows);
  } catch (error) {
    console.error("List blocks error:", error);
    res.status(500).json({ message: "Failed to fetch blocked users" });
  }
});

router.post("/blocks", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const { userId } = z.object({ userId: z.number().int().positive() }).parse(req.body);
    if (userId === req.userId) return res.status(400).json({ message: "You cannot block yourself" });
    const [target] = await db.select({ id: users.id }).from(users).where(eq(users.id, userId)).limit(1);
    if (!target) return res.status(404).json({ message: "User not found" });
    await db.insert(userBlocks).values({ blockerId: req.userId!, blockedId: userId }).onConflictDoNothing();
    res.status(201).json({ blocked: true, userId });
  } catch (error) {
    if (error instanceof z.ZodError) return res.status(400).json({ message: "Invalid request", errors: error.errors });
    console.error("Block user error:", error);
    res.status(500).json({ message: "Failed to block user" });
  }
});

router.delete("/blocks/:userId", authenticateToken, async (req: AuthRequest, res) => {
  try {
    await db
      .delete(userBlocks)
      .where(and(eq(userBlocks.blockerId, req.userId!), eq(userBlocks.blockedId, parseInt(req.params.userId))));
    res.status(204).send();
  } catch (error) {
    console.error("Unblock user error:", error);
    res.status(500).json({ message: "Failed to unblock user" });
  }
});

// ---------- Reports ----------

const createReportSchema = z.object({
  targetType: z.enum(["listing", "user"]),
  targetId: z.number().int().positive(),
  reason: z.enum(REPORT_REASONS),
  details: z.string().trim().max(2000).optional(),
});

router.post("/reports", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const input = createReportSchema.parse(req.body);

    if (input.targetType === "listing") {
      const [listing] = await db
        .select({ id: accommodations.id, landlordId: accommodations.landlordId })
        .from(accommodations)
        .where(eq(accommodations.id, input.targetId))
        .limit(1);
      if (!listing) return res.status(404).json({ message: "Listing not found" });
      if (listing.landlordId === req.userId) return res.status(400).json({ message: "You cannot report your own listing" });
    } else {
      if (input.targetId === req.userId) return res.status(400).json({ message: "You cannot report yourself" });
      const [user] = await db.select({ id: users.id }).from(users).where(eq(users.id, input.targetId)).limit(1);
      if (!user) return res.status(404).json({ message: "User not found" });
    }

    const [existing] = await db
      .select({ id: reports.id })
      .from(reports)
      .where(
        and(
          eq(reports.reporterId, req.userId!),
          eq(reports.targetType, input.targetType),
          eq(reports.targetId, input.targetId),
          eq(reports.status, "open"),
        ),
      )
      .limit(1);
    if (existing) return res.status(409).json({ message: "You already have an open report for this item" });

    const [created] = await db
      .insert(reports)
      .values({ ...input, reporterId: req.userId! })
      .returning();
    res.status(201).json({ id: created.id, status: created.status });
  } catch (error) {
    if (error instanceof z.ZodError) return res.status(400).json({ message: "Invalid request", errors: error.errors });
    console.error("Create report error:", error);
    res.status(500).json({ message: "Failed to submit report" });
  }
});

// ---------- Admin moderation ----------

router.get("/admin/reports", authenticateToken, requireAdmin, async (req: AuthRequest, res) => {
  try {
    const status = typeof req.query.status === "string" ? req.query.status : "open";
    const rows = await db
      .select()
      .from(reports)
      .where(eq(reports.status, status))
      .orderBy(desc(reports.createdAt))
      .limit(200);
    res.json(rows);
  } catch (error) {
    console.error("Admin list reports error:", error);
    res.status(500).json({ message: "Failed to fetch reports" });
  }
});

const resolveSchema = z.object({
  action: z.enum(["dismiss", "suspend_listing", "suspend_user"]),
  note: z.string().trim().max(2000).optional(),
});

router.put("/admin/reports/:id", authenticateToken, requireAdmin, async (req: AuthRequest, res) => {
  try {
    const reportId = parseInt(req.params.id);
    const { action, note } = resolveSchema.parse(req.body);

    const result = await db.transaction(async (tx) => {
      const [report] = await tx.select().from(reports).where(eq(reports.id, reportId)).limit(1).for("update");
      if (!report) return { code: 404 as const, message: "Report not found" };
      if (report.status !== "open") return { code: 409 as const, message: "Report is already resolved" };

      if (action === "suspend_listing") {
        if (report.targetType !== "listing") return { code: 400 as const, message: "Report is not about a listing" };
        await tx
          .update(accommodations)
          .set({ status: "SUSPENDED", updatedAt: new Date() })
          .where(eq(accommodations.id, report.targetId));
      } else if (action === "suspend_user") {
        if (report.targetType !== "user") return { code: 400 as const, message: "Report is not about a user" };
        const [target] = await tx.select({ userType: users.userType }).from(users).where(eq(users.id, report.targetId)).limit(1);
        if (target?.userType === "admin") return { code: 400 as const, message: "Admins cannot be suspended" };
        await tx.update(users).set({ isSuspended: true, updatedAt: new Date() }).where(eq(users.id, report.targetId));
      }

      await tx
        .update(reports)
        .set({
          status: action === "dismiss" ? "dismissed" : "actioned",
          resolution: note ?? null,
          resolvedBy: req.userId!,
          resolvedAt: new Date(),
        })
        .where(eq(reports.id, reportId));
      await tx.insert(moderationActions).values({
        adminId: req.userId!,
        reportId,
        action: action === "dismiss" ? "dismiss_report" : action,
        targetType: report.targetType,
        targetId: report.targetId,
        note: note ?? null,
      });
      return { code: 200 as const };
    });

    if (result.code !== 200) return res.status(result.code).json({ message: result.message });
    res.json({ id: reportId, status: action === "dismiss" ? "dismissed" : "actioned" });
  } catch (error) {
    if (error instanceof z.ZodError) return res.status(400).json({ message: "Invalid request", errors: error.errors });
    console.error("Admin resolve report error:", error);
    res.status(500).json({ message: "Failed to resolve report" });
  }
});

async function restore(kind: "listing" | "user", id: number, adminId: number, note?: string) {
  return db.transaction(async (tx) => {
    const updated =
      kind === "listing"
        ? await tx
            .update(accommodations)
            .set({ status: "ACTIVE", updatedAt: new Date() })
            .where(and(eq(accommodations.id, id), eq(accommodations.status, "SUSPENDED")))
            .returning({ id: accommodations.id })
        : await tx
            .update(users)
            .set({ isSuspended: false, updatedAt: new Date() })
            .where(and(eq(users.id, id), eq(users.isSuspended, true)))
            .returning({ id: users.id });
    if (updated.length === 0) return false;
    await tx.insert(moderationActions).values({
      adminId,
      action: kind === "listing" ? "restore_listing" : "restore_user",
      targetType: kind,
      targetId: id,
      note: note ?? null,
    });
    return true;
  });
}

router.post("/admin/listings/:id/restore", authenticateToken, requireAdmin, async (req: AuthRequest, res) => {
  try {
    const ok = await restore("listing", parseInt(req.params.id), req.userId!, req.body?.note);
    if (!ok) return res.status(404).json({ message: "No suspended listing with that id" });
    res.json({ restored: true });
  } catch (error) {
    console.error("Restore listing error:", error);
    res.status(500).json({ message: "Failed to restore listing" });
  }
});

router.post("/admin/users/:id/restore", authenticateToken, requireAdmin, async (req: AuthRequest, res) => {
  try {
    const ok = await restore("user", parseInt(req.params.id), req.userId!, req.body?.note);
    if (!ok) return res.status(404).json({ message: "No suspended user with that id" });
    res.json({ restored: true });
  } catch (error) {
    console.error("Restore user error:", error);
    res.status(500).json({ message: "Failed to restore user" });
  }
});

router.get("/admin/moderation-actions", authenticateToken, requireAdmin, async (_req: AuthRequest, res) => {
  try {
    const rows = await db.select().from(moderationActions).orderBy(desc(moderationActions.createdAt)).limit(200);
    res.json(rows);
  } catch (error) {
    console.error("List moderation actions error:", error);
    res.status(500).json({ message: "Failed to fetch moderation actions" });
  }
});

export default router;
