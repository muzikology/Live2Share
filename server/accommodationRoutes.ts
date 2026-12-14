import { Router } from "express";
import { z } from "zod";
import { db } from "./db";
import { accommodations, applications, favorites, users, roommates, tenantProfiles } from "@shared/schema";
import { eq, and, gte, lte, sql, or, isNull, inArray } from "drizzle-orm";
import { authenticateToken, requireLandlord, requireTenant, optionalAuth, type AuthRequest } from "./auth";
import { canSeePrivateListingData, isPubliclyVisible, redactListing } from "./listingPrivacy";
import { positiveIntParam } from "./params";
import { geocodeAddress } from "./geocoding";

const router = Router();
router.param("id", positiveIntParam);

// Helper function to convert snake_case to camelCase
function toCamelCase(obj: any): any {
  if (Array.isArray(obj)) {
    return obj.map(toCamelCase);
  } else if (obj !== null && obj !== undefined && obj.constructor === Object) {
    return Object.keys(obj).reduce((result, key) => {
      const camelKey = key.replace(/_([a-z])/g, (_, letter) => letter.toUpperCase());
      result[camelKey] = toCamelCase(obj[key]);
      return result;
    }, {} as any);
  }
  return obj;
}

function parseNumeric(value: unknown): number | undefined {
  if (value === undefined || value === null || value === "") return undefined;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : undefined;
}

// "south,west,north,east" in degrees; the viewport of a map.
function parseBoundingBox(value: unknown) {
  if (typeof value !== "string") return null;
  const parts = value.split(",").map(Number);
  if (parts.length !== 4 || parts.some(n => !Number.isFinite(n))) return null;
  const [south, west, north, east] = parts;
  if (south < -90 || north > 90 || south > north || west < -180 || east > 180 || west > east) return null;
  return { south, west, north, east };
}

function calculatePropertyMatchScore(property: any, profile: any): number {
  let score = 0;

  const rent = parseFloat(property.monthlyRent ?? "0");
  const budget = parseFloat(profile.monthlyBudget ?? "0");
  if (budget > 0) {
    if (rent <= budget) {
      score += 30;
    } else {
      const gap = rent - budget;
      const ratio = Math.max(0, 1 - gap / Math.max(1, budget));
      score += Math.round(30 * ratio);
    }
  }

  if (profile.preferredCity) {
    if (property.city === profile.preferredCity || property.area === profile.preferredCity) {
      score += 25;
    } else if (Array.isArray(profile.preferredSuburbs) && profile.preferredSuburbs.length > 0) {
      const suburbMatch = profile.preferredSuburbs.some((suburb: string) =>
        suburb.toLowerCase() === String(property.area || "").toLowerCase() ||
        suburb.toLowerCase() === String(property.city || "").toLowerCase()
      );
      if (suburbMatch) score += 20;
    }
  }

  const minBedrooms = profile.minBedrooms ?? 1;
  if (property.availableRooms >= minBedrooms) score += 15;

  const requiredFeatures = 0;
  if (profile.needsParking && property.hasParking) score += 10;
  if (profile.fibreRequired && property.hasWifi) score += 10;
  if (profile.furnishedRequired && property.furnished) score += 7;
  if (profile.pets && property.petsAllowed) score += 8;

  if (property.hasSecurity) score += 5;
  if (property.images?.length > 0) score += 5;

  return Math.min(100, Math.max(0, score));
}

// Helper function to calculate distance between two coordinates (Haversine formula)
function calculateDistance(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const R = 6371; // Earth's radius in km
  const dLat = (lat2 - lat1) * Math.PI / 180;
  const dLon = (lon2 - lon1) * Math.PI / 180;
  const a = 
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
    Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

// GET /api/accommodations/search - Advanced search with filters
// GET /api/accommodations          - same filters, returns the bare results array
router.get(["/search", "/"], optionalAuth, async (req: AuthRequest, res) => {
  try {
    const {
      province,
      area: areaParam,
      accommodationType,
      minRent,
      maxRent,
      minRooms: minRoomsParam,
      availableRooms,
      maxRooms,
      furnished,
      petsAllowed,
      wifi,
      parking,
      latitude,
      longitude,
      radius,
      university,
      genderPreference,
      sortBy = "relevance",
    } = req.query;
    const minRooms = minRoomsParam ?? availableRooms;

    // Google Places style input, e.g. "Melville, Johannesburg, South Africa" -> area + city
    let city = req.query.city as string | undefined;
    let area = areaParam as string | undefined;
    if (city && city.includes(",")) {
      const parts = city.split(",").map((s) => s.trim());
      if (parts.length >= 2) {
        area = parts[0];
        city = parts[1];
      }
    }

    const conditions: any[] = [
      eq(accommodations.isActive, true),
      eq(accommodations.status, "ACTIVE"),
      eq(accommodations.listingStatus, "PUBLISHED"),
    ];

    if (city) conditions.push(sql`lower(${accommodations.city}) = ${city.toLowerCase()}`);
    if (province) conditions.push(eq(accommodations.province, province as string));
    if (area) conditions.push(sql`lower(${accommodations.area}) = ${area.toLowerCase()}`);
    if (req.query.bbox !== undefined) {
      const box = parseBoundingBox(req.query.bbox);
      if (!box) return res.status(400).json({ message: "bbox must be south,west,north,east in valid degrees" });
      conditions.push(sql`${accommodations.latitude} IS NOT NULL AND ${accommodations.longitude} IS NOT NULL`);
      conditions.push(sql`round(${accommodations.latitude}::numeric, 2)::float8 BETWEEN ${box.south} AND ${box.north}`);
      conditions.push(sql`round(${accommodations.longitude}::numeric, 2)::float8 BETWEEN ${box.west} AND ${box.east}`);
    }
    if (accommodationType) conditions.push(eq(accommodations.accommodationType, accommodationType as string));
    if (req.query.roomsOnly === "true") {
      conditions.push(and(
        gte(accommodations.availableRooms, 1),
        or(
          eq(accommodations.isShared, true),
          inArray(accommodations.accommodationType, ["backyard_room", "commune", "student_res"]),
        ),
      ));
    }
    const listingType = typeof req.query.listingType === "string" ? req.query.listingType.toUpperCase() : undefined;
    if (listingType !== undefined) {
      if (listingType !== "RENT" && listingType !== "SALE") {
        return res.status(400).json({ message: "listingType must be RENT or SALE" });
      }
      conditions.push(eq(accommodations.listingType, listingType));
    }
    // Rent filters apply to the monthly rent; sale listings are priced by salePrice.
    const priceExpr = sql`(CASE WHEN ${accommodations.listingType} = 'SALE' THEN ${accommodations.salePrice} ELSE ${accommodations.monthlyRent} END)`;
    const minPrice = parseNumeric(minRent);
    const maxPrice = parseNumeric(maxRent);
    if (minPrice !== undefined) conditions.push(sql`${priceExpr} >= ${minPrice}`);
    if (maxPrice !== undefined) conditions.push(sql`${priceExpr} <= ${maxPrice}`);
    const minRoomsNum = parseNumeric(minRooms);
    if (minRoomsNum !== undefined) conditions.push(gte(accommodations.availableRooms, Math.trunc(minRoomsNum)));
    if (university) conditions.push(sql`${university as string} = ANY(${accommodations.nearbyUniversities})`);

    const userLat = parseNumeric(latitude);
    const userLon = parseNumeric(longitude);
    const maxRadius = parseNumeric(radius);
    const hasPoint = userLat !== undefined && userLon !== undefined;
    // Spatial filters use the same ~1 km rounding as the public coordinates, so repeated
    // narrow viewport/radius queries cannot be used to pinpoint an exact address.
    const latCol = sql`round(${accommodations.latitude}::numeric, 2)::float8`;
    const lonCol = sql`round(${accommodations.longitude}::numeric, 2)::float8`;
    const distanceExpr = hasPoint
      ? sql`(6371 * acos(least(1, greatest(-1, cos(radians(${userLat})) * cos(radians(${latCol})) * cos(radians(${lonCol}) - radians(${userLon})) + sin(radians(${userLat})) * sin(radians(${latCol}))))))`
      : null;
    if (hasPoint && maxRadius !== undefined) {
      // Bounding box lets the planner discard most rows before the trigonometry.
      const dLat = maxRadius / 111;
      const dLon = maxRadius / (111 * Math.max(0.01, Math.cos(userLat! * Math.PI / 180)));
      conditions.push(sql`${accommodations.latitude} IS NOT NULL AND ${accommodations.longitude} IS NOT NULL`);
      conditions.push(sql`${latCol} BETWEEN ${userLat! - dLat} AND ${userLat! + dLat}`);
      conditions.push(sql`${lonCol} BETWEEN ${userLon! - dLon} AND ${userLon! + dLon}`);
      conditions.push(sql`${distanceExpr} <= ${maxRadius}`);
    }
    if (furnished !== undefined) conditions.push(eq(accommodations.furnished, furnished === "true"));
    if (petsAllowed !== undefined) conditions.push(eq(accommodations.petsAllowed, petsAllowed === "true"));
    if (wifi !== undefined) conditions.push(eq(accommodations.hasWifi, wifi === "true"));
    if (parking !== undefined) conditions.push(eq(accommodations.hasParking, parking === "true"));
    if (genderPreference) conditions.push(or(
      eq(accommodations.genderPreference, genderPreference as string),
      eq(accommodations.genderPreference, "any")
    ));

    const whereClause = and(...conditions);
    const defaultLimit = req.path === "/" ? 50 : 20;
    const limit = Math.min(100, Math.max(1, Math.trunc(parseNumeric(req.query.limit) ?? defaultLimit)));
    const offset = Math.max(0, Math.trunc(parseNumeric(req.query.offset) ?? 0));

    const imageCount = sql`coalesce(cardinality(${accommodations.images}), 0)`;
    let orderBy: any[];
    switch (sortBy) {
      case "price_asc":
        orderBy = [sql`${priceExpr} ASC`, sql`${accommodations.id} ASC`];
        break;
      case "price_desc":
        orderBy = [sql`${priceExpr} DESC`, sql`${accommodations.id} ASC`];
        break;
      case "distance":
        orderBy = distanceExpr
          ? [sql`${distanceExpr} ASC NULLS LAST`, sql`${accommodations.id} ASC`]
          : [sql`${accommodations.createdAt} DESC`, sql`${accommodations.id} DESC`];
        break;
      case "newest":
        orderBy = [sql`${accommodations.createdAt} DESC`, sql`${accommodations.id} DESC`];
        break;
      default:
        orderBy = [
          distanceExpr
            ? sql`(${imageCount} * 10 + coalesce(100 - ${distanceExpr}, 0)) DESC`
            : sql`(${imageCount} * 10) DESC`,
          sql`${accommodations.id} ASC`,
        ];
    }

    const [rows, [{ count }]] = await Promise.all([
      db.select({
        listing: accommodations,
        distance: distanceExpr ? sql<number | null>`${distanceExpr}` : sql<number | null>`NULL`,
      })
        .from(accommodations)
        .where(whereClause)
        .orderBy(...orderBy)
        .limit(limit)
        .offset(offset),
      db.select({ count: sql<number>`count(*)::int` }).from(accommodations).where(whereClause),
    ]);

    let favoriteIds: Set<number> | null = null;
    if (req.userId && rows.length > 0) {
      const userFavorites = await db.select({ accommodationId: favorites.accommodationId })
        .from(favorites)
        .where(and(eq(favorites.userId, req.userId), inArray(favorites.accommodationId, rows.map((r) => r.listing.id))));
      favoriteIds = new Set(userFavorites.map((f) => f.accommodationId));
    } else if (req.userId) {
      favoriteIds = new Set();
    }

    const mapped = rows.map(({ listing, distance }) => {
      const dist = distance === null || distance === undefined ? null : Math.round(Number(distance) * 10) / 10;
      const withExtras = {
        ...listing,
        distance: dist,
        ...(favoriteIds && { isFavorite: favoriteIds.has(listing.id) }),
      };
      return toCamelCase(redactListing(withExtras, req));
    });

    if (req.path === "/") {
      return res.json(mapped);
    }
    res.json({
      total: count,
      limit,
      offset,
      results: mapped,
    });
  } catch (error) {
    console.error("Search accommodations error:", error);
    res.status(500).json({ message: "Failed to search accommodations" });
  }
});

router.get("/my-listings", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const listings = await db.select().from(accommodations)
      .where(and(
        eq(accommodations.landlordId, req.userId!),
        eq(accommodations.isActive, true)
      ));

    res.json(listings.map(item => toCamelCase(item)));
  } catch (error) {
    console.error("Get landlord listings error:", error);
    res.status(500).json({ message: "Failed to fetch your listings" });
  }
});

router.get("/matches", authenticateToken, requireTenant, async (req: AuthRequest, res) => {
  try {
    const [tenantProfile] = await db.select().from(tenantProfiles)
      .where(eq(tenantProfiles.userId, req.userId!))
      .limit(1);

    const tenantData = {
      preferredCity: (req.query.city as string) || tenantProfile?.preferredCity || "Johannesburg",
      preferredSuburbs: (req.query.suburbs as string)?.split(",").map(item => item.trim()).filter(Boolean) || tenantProfile?.preferredSuburbs || [],
      monthlyBudget: parseNumeric(req.query.maxBudget ?? req.query.budget ?? tenantProfile?.monthlyBudget) ?? 15000,
      minBedrooms: parseInt((req.query.bedrooms as string) || String(tenantProfile?.minBedrooms ?? 1), 10),
      needsParking: (req.query.needsParking as string) === "true" || tenantProfile?.needsParking === true,
      fibreRequired: (req.query.fibreRequired as string) === "true" || tenantProfile?.fibreRequired === true,
      furnishedRequired: (req.query.furnishedRequired as string) === "true" || tenantProfile?.furnishedRequired === true,
      pets: (req.query.pets as string) === "true" || tenantProfile?.pets === true,
    };

    let matches = await db.select().from(accommodations)
      .where(and(
        eq(accommodations.isActive, true),
        eq(accommodations.status, "ACTIVE")
      ));

    if (tenantData.preferredCity) {
      matches = matches.filter(item => item.city === tenantData.preferredCity || item.area === tenantData.preferredCity);
    }

    const scoredMatches = matches
      .map(property => ({
        ...property,
        matchScore: calculatePropertyMatchScore(property, tenantData),
      }))
      .filter(property => property.matchScore >= 40)
      .sort((a, b) => b.matchScore - a.matchScore)
      .slice(0, 20)
      .map(item => toCamelCase(redactListing(item, req)));

    res.json({
      total: scoredMatches.length,
      matches: scoredMatches,
    });
  } catch (error) {
    console.error("Get accommodation matches error:", error);
    res.status(500).json({ message: "Failed to calculate matches" });
  }
});

// GET /api/accommodations/:id/tenant-matches - Landlord view of tenants matching one of their listings
router.get("/:id/tenant-matches", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const id = parseInt(req.params.id);
    if (!Number.isFinite(id)) {
      return res.status(400).json({ message: "Invalid accommodation id" });
    }

    const [property] = await db.select().from(accommodations)
      .where(eq(accommodations.id, id))
      .limit(1);

    if (!property) {
      return res.status(404).json({ message: "Accommodation not found" });
    }

    if (property.landlordId !== req.userId && req.userType !== "admin") {
      return res.status(403).json({ message: "You do not have access to this listing's tenant matches" });
    }

    const profiles = await db.select({
      profile: tenantProfiles,
      tenant: {
        id: users.id,
        firstName: users.firstName,
        lastName: users.lastName,
        profileImage: users.profileImage,
        bio: users.bio,
        university: users.university,
        studyField: users.studyField,
        isVerified: users.isVerified,
      },
    })
      .from(tenantProfiles)
      .innerJoin(users, eq(tenantProfiles.userId, users.id));

    const scoredTenants = profiles
      .map(({ profile, tenant }) => ({
        tenant,
        matchScore: calculatePropertyMatchScore(property, profile),
      }))
      .filter(entry => entry.matchScore >= 40)
      .sort((a, b) => b.matchScore - a.matchScore)
      .slice(0, 20)
      .map(entry => toCamelCase(entry));

    res.json({
      accommodationId: id,
      total: scoredTenants.length,
      matches: scoredTenants,
    });
  } catch (error) {
    console.error("Get tenant matches error:", error);
    res.status(500).json({ message: "Failed to calculate tenant matches" });
  }
});

// GET /api/accommodations/:id - Get single accommodation with details
router.get("/:id", optionalAuth, async (req: AuthRequest, res) => {
  try {
    const id = parseInt(req.params.id);
    
    const [accommodation] = await db.select()
      .from(accommodations)
      .where(eq(accommodations.id, id))
      .limit(1);

    const isOwnerOrAdmin = !!accommodation && canSeePrivateListingData(req, accommodation);
    // Drafts, paused and removed listings are only visible to their owner (or an admin).
    if (!accommodation || (!isPubliclyVisible(accommodation) && !isOwnerOrAdmin)) {
      return res.status(404).json({ message: "Accommodation not found" });
    }

    // Contact details are deliberately not exposed; contact goes through in-app messaging.
    const [landlord] = await db.select({
      id: users.id,
      firstName: users.firstName,
      lastName: users.lastName,
      profileImage: users.profileImage,
      bio: users.bio,
      isVerified: users.isVerified,
      createdAt: users.createdAt,
    })
      .from(users)
      .where(eq(users.id, accommodation.landlordId))
      .limit(1);

    if (!isOwnerOrAdmin) {
      await db.update(accommodations)
        .set({ viewCount: sql`${accommodations.viewCount} + 1` })
        .where(eq(accommodations.id, id));
    }

    let isFavorite = false;
    if (req.userId) {
      const [favorite] = await db.select()
        .from(favorites)
        .where(and(
          eq(favorites.userId, req.userId),
          eq(favorites.accommodationId, id)
        ))
        .limit(1);
      isFavorite = !!favorite;
    }

    const currentRoommates = await db.select({
      id: roommates.id,
      userId: roommates.userId,
      moveInDate: roommates.moveInDate,
      monthlyShare: roommates.monthlyShare,
      isCurrentResident: roommates.isCurrentResident,
      user: {
        id: users.id,
        firstName: users.firstName,
        lastName: users.lastName,
        profileImage: users.profileImage,
        bio: users.bio,
        university: users.university,
        studyField: users.studyField,
        yearOfStudy: users.yearOfStudy,
        lifestyle: users.lifestyle,
        preferences: users.preferences,
        hobbies: users.hobbies,
        sleepSchedule: users.sleepSchedule,
        cleanlinessLevel: users.cleanlinessLevel,
        noiseLevel: users.noiseLevel,
        guestPolicy: users.guestPolicy,
        gender: users.gender,
        isVerified: users.isVerified,
      }
    })
      .from(roommates)
      .innerJoin(users, eq(roommates.userId, users.id))
      .where(and(
        eq(roommates.accommodationId, id),
        eq(roommates.isCurrentResident, true),
        or(
          isNull(roommates.moveOutDate),
          gte(roommates.moveOutDate, new Date())
        )
      ));

    // The exact address is disclosed to an applicant whose application the landlord approved.
    let addressDisclosed = isOwnerOrAdmin;
    if (!addressDisclosed && req.userId) {
      const [approved] = await db.select({ id: applications.id })
        .from(applications)
        .where(and(
          eq(applications.accommodationId, id),
          eq(applications.applicantId, req.userId),
          eq(applications.status, "approved"),
        ))
        .limit(1);
      addressDisclosed = !!approved;
    }

    const publicListing = redactListing(accommodation, req);
    const listingView = addressDisclosed && !isOwnerOrAdmin
      ? { ...publicListing, address: accommodation.address, latitude: accommodation.latitude, longitude: accommodation.longitude }
      : publicListing;

    res.json(toCamelCase({
      ...listingView,
      addressDisclosed,
      landlord,
      isFavorite,
      currentRoommates,
    }));
  } catch (error) {
    console.error("Get accommodation error:", error);
    res.status(500).json({ message: "Failed to get accommodation" });
  }
});

// Fields a landlord may supply when creating or editing a listing.
// Ownership and moderation fields (landlordId, status, listingStatus, isActive, counters) are never client-writable.
const optionalDecimal = z
  .union([z.number(), z.string()])
  .optional()
  .transform((value) => (value === undefined ? undefined : String(value)));

const accommodationFieldsSchema = z.object({
  title: z.string().min(3).max(200),
  description: z.string().min(10).max(2000),
  address: z.string().min(3),
  area: z.string().min(2),
  city: z.string().min(2),
  province: z.string().min(2),
  postalCode: z.string().min(2),
  latitude: z.number().min(-90).max(90).optional().transform((value) => value === undefined ? undefined : String(value)),
  longitude: z.number().min(-180).max(180).optional().transform((value) => value === undefined ? undefined : String(value)),
  monthlyRent: z.union([z.number(), z.string()]).transform((value) => String(value)).optional(),
  listingType: z.enum(["RENT", "SALE"]).optional(),
  salePrice: z.union([z.number().positive(), z.string().regex(/^\d+(\.\d+)?$/)]).transform((value) => String(value)).optional(),
  deposit: optionalDecimal,
  utilitiesIncluded: z.boolean().optional(),
  utilitiesCost: optionalDecimal,
  availableFrom: z.string().optional(),
  leaseDuration: z.number().int().positive().optional(),
  accommodationType: z.string().min(2),
  totalRooms: z.number().int().positive(),
  availableRooms: z.number().int().positive(),
  bathrooms: z.number().int().positive(),
  furnished: z.boolean().optional(),
  hasWifi: z.boolean().optional(),
  hasParking: z.boolean().optional(),
  petsAllowed: z.boolean().optional(),
  hasLaundry: z.boolean().optional(),
  hasKitchen: z.boolean().optional(),
  hasSecurity: z.boolean().optional(),
  images: z.array(z.string().url()).optional(),
  amenities: z.array(z.string()).optional(),
  nearbyUniversities: z.array(z.string()).optional(),
  transportLinks: z.array(z.string()).optional(),
  houseRules: z.array(z.string()).optional(),
  minimumStayMonths: z.number().int().optional(),
  genderPreference: z.string().optional(),
  isShared: z.boolean().optional(),
  rentSplitEnabled: z.boolean().optional(),
  rentPerPerson: optionalDecimal,
});

function parseAvailableFrom(value: string | undefined): Date | undefined {
  if (!value) return undefined;
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? undefined : parsed;
}

// POST /api/accommodations - Create new accommodation (landlords only)
router.post("/", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const accommodationData = accommodationFieldsSchema.extend({
      sourceType: z.enum(["LANDLORD", "AGENT", "PARTNER"]).optional(),
      sourceOwnerId: z.number().optional(),
      sourceExternalId: z.string().optional(),
    }).parse(req.body);

    const listingType = accommodationData.listingType ?? "RENT";
    if (listingType === "SALE" && !accommodationData.salePrice) {
      return res.status(400).json({ message: "Validation error", errors: [{ path: ["salePrice"], message: "salePrice is required for SALE listings" }] });
    }
    if (listingType === "RENT" && !accommodationData.monthlyRent) {
      return res.status(400).json({ message: "Validation error", errors: [{ path: ["monthlyRent"], message: "monthlyRent is required for RENT listings" }] });
    }

    const located = accommodationData.latitude === undefined || accommodationData.longitude === undefined
      ? await geocodeAddress(`${accommodationData.address}, ${accommodationData.area}, ${accommodationData.city}, ${accommodationData.province}`)
      : null;

    const insertionData = {
      ...accommodationData,
      ...(located && { latitude: String(located.latitude), longitude: String(located.longitude) }),
      listingType,
      monthlyRent: accommodationData.monthlyRent ?? "0",
      salePrice: listingType === "SALE" ? accommodationData.salePrice : undefined,
      landlordId: req.userId!,
      listingStatus: "PUBLISHED",
      status: "ACTIVE",
      sourceType: accommodationData.sourceType || "LANDLORD",
      sourceOwnerId: accommodationData.sourceOwnerId || req.userId!,
      availableFrom: parseAvailableFrom(accommodationData.availableFrom),
      createdAt: new Date(),
      updatedAt: new Date(),
    };

    const [newAccommodation] = await db.insert(accommodations).values(insertionData).returning();

    res.status(201).json(toCamelCase(newAccommodation));
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ 
        message: "Validation error", 
        errors: error.errors 
      });
    }
    console.error("Create accommodation error:", error);
    res.status(500).json({ message: "Failed to create accommodation" });
  }
});

// PUT /api/accommodations/:id - Update accommodation
router.put("/:id", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const id = parseInt(req.params.id);
    
    const accommodation = await db.query.accommodations.findFirst({
      where: eq(accommodations.id, id),
    });

    if (!accommodation) {
      return res.status(404).json({ message: "Accommodation not found" });
    }

    if (accommodation.landlordId !== req.userId) {
      return res.status(403).json({ message: "Not authorized to update this accommodation" });
    }

    // Only whitelisted, validated fields are applied; anything else in the body is ignored.
    const { availableFrom, ...changes } = accommodationFieldsSchema.partial().parse(req.body);

    // A changed address invalidates old coordinates; re-resolve them when none were supplied.
    const addressChanged = ["address", "area", "city", "province"].some(
      key => (changes as any)[key] !== undefined && (changes as any)[key] !== (accommodation as any)[key]);
    if (addressChanged && changes.latitude === undefined && changes.longitude === undefined) {
      const merged = { ...accommodation, ...changes };
      const located = await geocodeAddress(`${merged.address}, ${merged.area}, ${merged.city}, ${merged.province}`);
      if (located) {
        changes.latitude = String(located.latitude);
        changes.longitude = String(located.longitude);
      }
    }
    const [updated] = await db.update(accommodations)
      .set({
        ...changes,
        ...(availableFrom !== undefined && { availableFrom: parseAvailableFrom(availableFrom) }),
        updatedAt: new Date(),
      })
      .where(eq(accommodations.id, id))
      .returning();

    res.json(toCamelCase(updated));
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ message: "Validation error", errors: error.errors });
    }
    console.error("Update accommodation error:", error);
    res.status(500).json({ message: "Failed to update accommodation" });
  }
});

// DELETE /api/accommodations/:id - Delete (deactivate) accommodation
router.delete("/:id", authenticateToken, requireLandlord, async (req: AuthRequest, res) => {
  try {
    const id = parseInt(req.params.id);
    
    const accommodation = await db.query.accommodations.findFirst({
      where: eq(accommodations.id, id),
    });

    if (!accommodation) {
      return res.status(404).json({ message: "Accommodation not found" });
    }

    if (accommodation.landlordId !== req.userId) {
      return res.status(403).json({ message: "Not authorized to delete this accommodation" });
    }

    await db.update(accommodations)
      .set({ isActive: false, updatedAt: new Date() })
      .where(eq(accommodations.id, id));

    res.json({ message: "Accommodation deleted successfully" });
  } catch (error) {
    console.error("Delete accommodation error:", error);
    res.status(500).json({ message: "Failed to delete accommodation" });
  }
});

// POST /api/accommodations/:id/favorite - Toggle favorite
router.post("/:id/favorite", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const accommodationId = parseInt(req.params.id);
    
    const existing = await db.query.favorites.findFirst({
      where: and(
        eq(favorites.userId, req.userId!),
        eq(favorites.accommodationId, accommodationId)
      ),
    });

    if (existing) {
      await db.delete(favorites).where(
        and(
          eq(favorites.userId, req.userId!),
          eq(favorites.accommodationId, accommodationId)
        )
      );
      res.json({ isFavorite: false, message: "Removed from favorites" });
    } else {
      await db.insert(favorites).values({
        userId: req.userId!,
        accommodationId,
        createdAt: new Date(),
      });
      res.json({ isFavorite: true, message: "Added to favorites" });
    }
  } catch (error) {
    console.error("Toggle favorite error:", error);
    res.status(500).json({ message: "Failed to update favorite" });
  }
});

// GET /api/accommodations/user/favorites - Get user's favorites
router.get("/user/favorites", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const userFavorites = await db.select()
      .from(favorites)
      .where(eq(favorites.userId, req.userId!));

    const results = await Promise.all(
      userFavorites.map(async (fav) => {
        const [accommodation] = await db.select()
          .from(accommodations)
          .where(eq(accommodations.id, fav.accommodationId))
          .limit(1);

        return {
          ...accommodation,
          isFavorite: true,
        };
      })
    );

    res.json(results.filter(r => r.id).map(r => toCamelCase(redactListing(r, req))));
  } catch (error) {
    console.error("Get favorites error:", error);
    res.status(500).json({ message: "Failed to get favorites" });
  }
});

// GET /api/accommodations/:id/roommates - Get current roommates for an accommodation
router.get("/:id/roommates", optionalAuth, async (req: AuthRequest, res) => {
  try {
    const id = parseInt(req.params.id);
    if (!Number.isInteger(id)) {
      return res.status(400).json({ message: "Invalid accommodation id" });
    }

    const [listing] = await db.select().from(accommodations).where(eq(accommodations.id, id)).limit(1);
    if (!listing || (!isPubliclyVisible(listing) && !canSeePrivateListingData(req, listing))) {
      return res.status(404).json({ message: "Accommodation not found" });
    }

    const currentRoommates = await db.select({
      id: roommates.id,
      userId: roommates.userId,
      moveInDate: roommates.moveInDate,
      monthlyShare: roommates.monthlyShare,
      isCurrentResident: roommates.isCurrentResident,
      user: {
        id: users.id,
        firstName: users.firstName,
        lastName: users.lastName,
        profileImage: users.profileImage,
        bio: users.bio,
        university: users.university,
        studyField: users.studyField,
        yearOfStudy: users.yearOfStudy,
        lifestyle: users.lifestyle,
        preferences: users.preferences,
        hobbies: users.hobbies,
        sleepSchedule: users.sleepSchedule,
        cleanlinessLevel: users.cleanlinessLevel,
        noiseLevel: users.noiseLevel,
        guestPolicy: users.guestPolicy,
        gender: users.gender,
        isVerified: users.isVerified,
      }
    })
      .from(roommates)
      .innerJoin(users, eq(roommates.userId, users.id))
      .where(and(
        eq(roommates.accommodationId, id),
        eq(roommates.isCurrentResident, true),
        or(
          isNull(roommates.moveOutDate),
          gte(roommates.moveOutDate, new Date())
        )
      ));

    res.json(toCamelCase(currentRoommates));
  } catch (error) {
    console.error("Get roommates error:", error);
    res.status(500).json({ message: "Failed to get roommates" });
  }
});

export default router;
