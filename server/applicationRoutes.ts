import { Router } from "express";
import { z } from "zod";
import { and, desc, eq } from "drizzle-orm";
import { db } from "./db";
import { accommodations, applications, users } from "@shared/schema";
import { authenticateToken, type AuthRequest } from "./auth";

const router = Router();

const createApplicationSchema = z.object({
  accommodationId: z.coerce.number().int().positive(),
  message: z.string().min(1),
  preferredMoveInDate: z.coerce.date(),
  budgetRange: z.string().min(1),
});

// POST /api/applications - the applicant is always the authenticated user
router.post("/applications", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const data = createApplicationSchema.parse(req.body);

    const [accommodation] = await db
      .select({ id: accommodations.id })
      .from(accommodations)
      .where(eq(accommodations.id, data.accommodationId))
      .limit(1);
    if (!accommodation) {
      return res.status(404).json({ message: "Accommodation not found" });
    }

    const [created] = await db
      .insert(applications)
      .values({ ...data, applicantId: req.userId!, status: "pending" })
      .returning();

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
      rows.map(({ application, applicant }) => {
        const { password: _password, ...safeApplicant } = applicant;
        return { ...application, applicant: safeApplicant };
      }),
    );
  } catch (error) {
    console.error("Fetch applications error:", error);
    res.status(500).json({ message: "Failed to fetch applications" });
  }
});

export default router;
