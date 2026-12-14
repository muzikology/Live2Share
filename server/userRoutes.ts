import { Router } from "express";
import { z } from "zod";
import { db } from "./db";
import { users, tenantProfiles } from "@shared/schema";
import { and, eq, ne } from "drizzle-orm";
import { authenticateToken, type AuthRequest } from "./auth";
import { publicProfile } from "./publicProfile";
import { optionalPhoneSchema } from "./phone";

const router = Router();

const updateProfileSchema = z.object({
  firstName: z.string().min(1).optional(),
  lastName: z.string().min(1).optional(),
  phone: optionalPhoneSchema,
  bio: z.string().max(500).optional(),
  dateOfBirth: z.string().optional(),
  gender: z.string().optional(),
  nationality: z.string().optional(),
  university: z.string().optional(),
  studyField: z.string().optional(),
  yearOfStudy: z.number().optional(),
  lifestyle: z.array(z.string()).optional(),
  preferences: z.array(z.string()).optional(),
  hobbies: z.array(z.string()).optional(),
  dietaryRestrictions: z.array(z.string()).optional(),
  sleepSchedule: z.string().nullable().optional(),
  cleanlinessLevel: z.number().int().min(1).max(10).nullable().optional(),
  noiseLevel: z.number().min(1).max(10).optional(),
  guestPolicy: z.string().optional(),
  emergencyContactName: z.string().optional(),
  emergencyContactPhone: z.string().optional(),
});

const tenantPreferenceSchema = z.object({
  monthlyBudget: z.number().positive().optional(),
  preferredCity: z.string().optional(),
  preferredSuburbs: z.array(z.string()).optional(),
  minBedrooms: z.number().int().min(1).max(10).optional(),
  maxBedrooms: z.number().int().min(1).max(10).optional(),
  employmentStatus: z.string().optional(),
  moveInDate: z.union([z.string().date(), z.string().datetime({ local: true })]).optional(),
  pets: z.boolean().optional(),
  furnishedRequired: z.boolean().optional(),
  hasCar: z.boolean().optional(),
  needsParking: z.boolean().optional(),
  fibreRequired: z.boolean().optional(),
});

// GET /api/users/:id - Get public user profile
router.get("/:id", async (req, res, next) => {
  try {
    // Non-numeric segments (e.g. "search") belong to later routes.
    if (!/^\d+$/.test(req.params.id)) return next();
    const userId = parseInt(req.params.id);
    const user = await db.query.users.findFirst({
      where: eq(users.id, userId),
    });

    if (!user) {
      return res.status(404).json({ message: "User not found" });
    }

    res.json(publicProfile(user));
  } catch (error) {
    console.error("Get user error:", error);
    res.status(500).json({ message: "Failed to get user" });
  }
});

router.get("/me/preferences", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const [profile] = await db.select().from(tenantProfiles)
      .where(eq(tenantProfiles.userId, req.userId!))
      .limit(1);

    res.json(profile || null);
  } catch (error) {
    console.error("Get tenant preferences error:", error);
    res.status(500).json({ message: "Failed to fetch preferences" });
  }
});

router.put("/me/preferences", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const payload = tenantPreferenceSchema.parse(req.body);
    const values = {
      ...payload,
      userId: req.userId!,
      monthlyBudget: payload.monthlyBudget !== undefined ? String(payload.monthlyBudget) : undefined,
      moveInDate: payload.moveInDate ? new Date(payload.moveInDate) : undefined,
      updatedAt: new Date(),
    };

    const [existingProfile] = await db.select().from(tenantProfiles)
      .where(eq(tenantProfiles.userId, req.userId!))
      .limit(1);

    let profile;
    if (existingProfile) {
      [profile] = await db.update(tenantProfiles)
        .set(values)
        .where(eq(tenantProfiles.userId, req.userId!))
        .returning();
    } else {
      [profile] = await db.insert(tenantProfiles).values({
        ...values,
        createdAt: new Date(),
      }).returning();
    }

    res.status(existingProfile ? 200 : 201).json(profile);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ message: "Validation error", errors: error.errors });
    }
    console.error("Update tenant preferences error:", error);
    res.status(500).json({ message: "Failed to save preferences" });
  }
});

// PUT /api/users/me - Update current user profile
router.put("/me", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const updates = updateProfileSchema.parse(req.body);
    const parsedUpdates = {
      ...updates,
      dateOfBirth: updates.dateOfBirth ? new Date(updates.dateOfBirth) : undefined,
    };

    // A different number is unverified until it is verified again. Verification itself is only ever
    // set by the server (no client field can do it), and is never proof of identity.
    const phoneReset: { isPhoneVerified?: boolean } = {};
    if (updates.phone !== undefined) {
      const [current] = await db.select({ phone: users.phone }).from(users).where(eq(users.id, req.userId!)).limit(1);
      if (current && current.phone !== updates.phone) phoneReset.isPhoneVerified = false;
    }

    const [updatedUser] = await db.update(users)
      .set({ ...parsedUpdates, ...phoneReset, updatedAt: new Date() })
      .where(eq(users.id, req.userId!))
      .returning();

    if (!updatedUser) {
      return res.status(404).json({ message: "User not found" });
    }

    const { password, ...userWithoutPassword } = updatedUser;
    res.json(userWithoutPassword);
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ 
        message: "Validation error", 
        errors: error.errors 
      });
    }
    console.error("Update profile error:", error);
    res.status(500).json({ message: "Failed to update profile" });
  }
});

// POST /api/users/me/verification-documents
router.post("/me/verification-documents", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const { documents } = z.object({
      documents: z.array(z.string().url())
    }).parse(req.body);

    const user = await db.query.users.findFirst({
      where: eq(users.id, req.userId!),
    });

    if (!user) {
      return res.status(404).json({ message: "User not found" });
    }

    const existingDocs = user.verificationDocuments || [];
    const updatedDocs = [...existingDocs, ...documents];

    await db.update(users)
      .set({ 
        verificationDocuments: updatedDocs,
        updatedAt: new Date()
      })
      .where(eq(users.id, req.userId!));

    res.json({ 
      message: "Documents uploaded successfully",
      documents: updatedDocs
    });
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ 
        message: "Validation error", 
        errors: error.errors 
      });
    }
    console.error("Upload documents error:", error);
    res.status(500).json({ message: "Failed to upload documents" });
  }
});

// GET /api/users/search - Search for roommates (public profile fields only)
router.get("/search", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const filters = z.object({
      university: z.string().optional(),
      studyField: z.string().optional(),
    }).safeParse(req.query);
    if (!filters.success) {
      return res.status(400).json({ message: "Invalid search filters" });
    }
    const { university, studyField } = filters.data;

    const results = await db.select().from(users)
      .where(and(eq(users.userType, "tenant"), ne(users.id, req.userId!)))
      .limit(50);

    res.json(
      results
        .filter((user) =>
          (!university || user.university?.toLowerCase() === university.toLowerCase()) &&
          (!studyField || user.studyField?.toLowerCase() === studyField.toLowerCase()))
        .map(publicProfile),
    );
  } catch (error) {
    console.error("Search users error:", error);
    res.status(500).json({ message: "Failed to search users" });
  }
});

export default router;
