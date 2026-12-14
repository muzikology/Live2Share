import { type User } from "@shared/schema";

export interface Viewer {
  userId?: number;
  userType?: string;
}

// Only the listing owner and admins may see the exact address and coordinates.
// Everyone else gets the suburb/city and coordinates rounded to ~1 km.
export function canSeePrivateListingData(viewer: Viewer, listing: { landlordId: number }): boolean {
  return viewer.userType === "admin" || (viewer.userId !== undefined && viewer.userId === listing.landlordId);
}

export function isPubliclyVisible(listing: {
  isActive: boolean;
  status: string;
  listingStatus: string;
}): boolean {
  return listing.isActive && listing.status === "ACTIVE" && listing.listingStatus === "PUBLISHED";
}

function roundCoordinate(value: string | null): string | null {
  if (value === null || value === undefined) return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed.toFixed(2) : null;
}

export function redactListing<
  T extends {
    landlordId: number;
    address: string;
    area: string;
    city: string;
    latitude: string | null;
    longitude: string | null;
    sourceOwnerId: number | null;
    sourceExternalId: string | null;
  },
>(listing: T, viewer: Viewer): T {
  if (canSeePrivateListingData(viewer, listing)) return listing;
  return {
    ...listing,
    address: `${listing.area}, ${listing.city}`,
    latitude: roundCoordinate(listing.latitude),
    longitude: roundCoordinate(listing.longitude),
    sourceOwnerId: null,
    sourceExternalId: null,
  };
}

// Fields a landlord needs to assess an applicant. No contact details, identity
// documents, date of birth, student number or emergency contacts.
export function applicantSummary(user: User) {
  const {
    id, firstName, lastName, profileImage, bio, userType, university, studyField,
    yearOfStudy, lifestyle, preferences, sleepSchedule, cleanlinessLevel, noiseLevel,
    guestPolicy, isVerified, isEmailVerified, createdAt,
  } = user;
  return {
    id, firstName, lastName, profileImage, bio, userType, university, studyField,
    yearOfStudy, lifestyle, preferences, sleepSchedule, cleanlinessLevel, noiseLevel,
    guestPolicy, isVerified, isEmailVerified, createdAt,
  };
}
