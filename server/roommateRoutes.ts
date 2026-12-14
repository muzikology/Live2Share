import { Router } from "express";
import { z } from "zod";
import { db } from "./db";
import { notifyRoommateAccepted, notifyRoommateRequest } from "./notifications";
import { users, roommateRequests, tenantProfiles, userBlocks } from "@shared/schema";
import { eq, and, ne, or, desc, type SQL } from "drizzle-orm";
import { isBlockedEitherWay } from "./moderationRoutes";
import { alias } from "drizzle-orm/pg-core";
import { authenticateToken, requireTenant, type AuthRequest } from "./auth";
import { getCompatibilityBreakdown } from "./compatibility";
import { publicProfile } from "./publicProfile";
import { positiveIntParam } from "./params";

const router = Router();
router.param("id", positiveIntParam);
router.param("userId", positiveIntParam);
const tenantWithHousing = (where: SQL | undefined) => db
  .select({ user: users, housing: tenantProfiles })
  .from(users)
  .leftJoin(tenantProfiles, eq(tenantProfiles.userId, users.id))
  .where(and(eq(users.userType, "tenant"), where));

// GET /api/roommates/potential - Find potential roommates
router.get("/potential", authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    const filters = z.object({
      university: z.string().optional(),
      studyField: z.string().optional(),
      minCompatibility: z.coerce.number().int().min(0).max(100).default(0),
    }).safeParse(req.query);
    if (!filters.success) return res.status(400).json({ message: "Invalid match filters" });
    const { university, studyField, minCompatibility } = filters.data;
    const [current] = await tenantWithHousing(eq(users.id, req.userId!));
    if (!current) return res.status(404).json({ message: "User not found" });
    const candidates = await tenantWithHousing(and(ne(users.id, req.userId!), eq(users.isSuspended, false)));
    const blocked = await db.select({ a: userBlocks.blockerId, b: userBlocks.blockedId }).from(userBlocks)
      .where(or(eq(userBlocks.blockerId, req.userId!), eq(userBlocks.blockedId, req.userId!)));
    const hidden = new Set(blocked.map(({ a, b }) => (a === req.userId ? b : a)));
    const matches = candidates
      .filter(({ user }) => !hidden.has(user.id))
      .filter(({ user }) =>
        (!university || user.university?.toLowerCase() === university.toLowerCase()) &&
        (!studyField || user.studyField?.toLowerCase() === studyField.toLowerCase()))
      .map(({ user, housing }) => ({
        user: publicProfile(user),
        compatibilityScore: getCompatibilityBreakdown(current.user, user, current.housing, housing).score,
      }))
      .filter(({ compatibilityScore }) =>
        minCompatibility === 0 || (compatibilityScore !== null && compatibilityScore >= minCompatibility))
      .sort((a, b) => (b.compatibilityScore ?? -1) - (a.compatibilityScore ?? -1));
    res.json(matches);
  } catch (error) {
    console.error("Find potential roommates error:", error);
    res.status(500).json({ message: "Failed to find potential roommates" });
  }
});

// GET /api/roommates/compatibility/:userId - Get detailed compatibility with a specific user
router.get("/compatibility/:userId", authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    const targetUserId = Number(req.params.userId);
    if (!Number.isInteger(targetUserId) || targetUserId < 1 || targetUserId > 2147483647 || targetUserId === req.userId) {
      return res.status(400).json({ message: "Invalid roommate ID" });
    }
    
    const [[current], [target]] = await Promise.all([
      tenantWithHousing(eq(users.id, req.userId!)),
      tenantWithHousing(eq(users.id, targetUserId)),
    ]);

    if (!current || !target || target.user.isSuspended || await isBlockedEitherWay(req.userId!, targetUserId)) {
      return res.status(404).json({ message: "User not found" });
    }

    res.json({
      user: publicProfile(target.user),
      ...getCompatibilityBreakdown(current.user, target.user, current.housing, target.housing),
    });
  } catch (error) {
    console.error("Get compatibility error:", error);
    res.status(500).json({ message: "Failed to calculate compatibility" });
  }
});

// POST /api/roommates/request (also /requests) - Send a roommate request
router.post(["/request", "/requests"], authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    const body = z.object({
      targetUserId: z.number().optional(),
      receiverId: z.number().optional(), // alias used by the mobile client
      message: z.string().optional(),
      accommodationId: z.number().optional(),
    }).parse(req.body);
    const targetUserId = body.targetUserId ?? body.receiverId;
    const message = body.message;

    if (targetUserId === undefined) {
      return res.status(400).json({ message: "targetUserId is required" });
    }
    if (targetUserId === req.userId) {
      return res.status(400).json({ message: "You cannot send a request to yourself" });
    }

    // Check if target user exists and is a tenant
    const [target] = await tenantWithHousing(eq(users.id, targetUserId));

    if (!target) {
      return res.status(404).json({ message: "User not found or not a tenant" });
    }

    // Check if request already exists
    const existingRequest = await db.query.roommateRequests.findFirst({
      where: and(
        eq(roommateRequests.requesterId, req.userId!),
        eq(roommateRequests.targetUserId, targetUserId)
      ),
    });

    if (existingRequest) {
      return res.status(400).json({ message: "Request already sent" });
    }

    // Calculate compatibility
    const [current] = await tenantWithHousing(eq(users.id, req.userId!));
    if (!current) return res.status(404).json({ message: "User not found" });
    const compatibilityScore = getCompatibilityBreakdown(current.user, target.user, current.housing, target.housing).score;

    // Create request
    const [request] = await db.insert(roommateRequests).values({
      requesterId: req.userId!,
      targetUserId,
      accommodationId: body.accommodationId ?? null,
      compatibilityScore,
      message: message || null,
      status: "pending",
    }).returning();

    notifyRoommateRequest(request.id);
    res.status(201).json(request);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ 
        message: "Validation error", 
        errors: error.errors 
      });
    }
    console.error("Send roommate request error:", error);
    res.status(500).json({ message: "Failed to send request" });
  }
});

// Loads requests with sender/receiver profiles (password never included)
const requestSender = alias(users, "request_sender");
const requestReceiver = alias(users, "request_receiver");

async function loadRequests(where: SQL | undefined) {
  const rows = await db
    .select({ request: roommateRequests, sender: requestSender, receiver: requestReceiver })
    .from(roommateRequests)
    .innerJoin(requestSender, eq(roommateRequests.requesterId, requestSender.id))
    .innerJoin(requestReceiver, eq(roommateRequests.targetUserId, requestReceiver.id))
    .where(where)
    .orderBy(desc(roommateRequests.createdAt));

  return rows.map(({ request, sender, receiver }) => ({
      ...request,
      senderId: request.requesterId,
      receiverId: request.targetUserId,
      sender: publicProfile(sender),
      receiver: publicProfile(receiver),
  }));
}

// GET /api/roommates/requests/sent - Get sent requests
router.get("/requests/sent", authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    res.json(await loadRequests(eq(roommateRequests.requesterId, req.userId!)));
  } catch (error) {
    console.error("Get sent requests error:", error);
    res.status(500).json({ message: "Failed to get requests" });
  }
});

// GET /api/roommates/requests/received - Get received requests
router.get("/requests/received", authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    res.json(await loadRequests(eq(roommateRequests.targetUserId, req.userId!)));
  } catch (error) {
    console.error("Get received requests error:", error);
    res.status(500).json({ message: "Failed to get requests" });
  }
});

// PUT /api/roommates/requests/:id          body { status: accepted|rejected }
// PUT /api/roommates/requests/:id/:action  action: accept|decline|reject
router.put(["/requests/:id", "/requests/:id/:action"], authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    const requestId = parseInt(req.params.id);
    const actionMap: Record<string, "accepted" | "rejected"> = {
      accept: "accepted",
      decline: "rejected",
      reject: "rejected",
    };
    const status = req.params.action
      ? actionMap[req.params.action]
      : z.object({ status: z.enum(["accepted", "rejected"]) }).parse(req.body).status;
    if (!status) {
      return res.status(400).json({ message: "Invalid action" });
    }

    // Verify this is the target user
    const request = await db.query.roommateRequests.findFirst({
      where: eq(roommateRequests.id, requestId),
    });

    if (!request) {
      return res.status(404).json({ message: "Request not found" });
    }

    if (request.targetUserId !== req.userId) {
      return res.status(403).json({ message: "Not authorized to update this request" });
    }

    if (request.status !== "pending") {
      return res.status(400).json({ message: "Request has already been answered" });
    }

    // Update request
    const [updatedRequest] = await db.update(roommateRequests)
      .set({ status, respondedAt: new Date() })
      .where(eq(roommateRequests.id, requestId))
      .returning();

    if (status === "accepted") notifyRoommateAccepted(updatedRequest.id);
    res.json(updatedRequest);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ 
        message: "Validation error", 
        errors: error.errors 
      });
    }
    console.error("Update request error:", error);
    res.status(500).json({ message: "Failed to update request" });
  }
});

// DELETE /api/roommates/requests/:id - Cancel a pending request you sent
router.delete("/requests/:id", authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    const requestId = parseInt(req.params.id);
    const request = await db.query.roommateRequests.findFirst({
      where: eq(roommateRequests.id, requestId),
    });

    if (!request) {
      return res.status(404).json({ message: "Request not found" });
    }
    if (request.requesterId !== req.userId) {
      return res.status(403).json({ message: "Not authorized to cancel this request" });
    }
    if (request.status !== "pending") {
      return res.status(400).json({ message: "Only pending requests can be cancelled" });
    }

    await db.delete(roommateRequests).where(eq(roommateRequests.id, requestId));
    res.json({ message: "Request cancelled" });
  } catch (error) {
    console.error("Cancel request error:", error);
    res.status(500).json({ message: "Failed to cancel request" });
  }
});

export default router;
