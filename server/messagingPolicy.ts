import { and, eq, or } from "drizzle-orm";
import { db } from "./db";
import { accommodations, applications, messages, roommateRequests, users } from "@shared/schema";
import { isBlockedEitherWay } from "./moderationRoutes";

export type MessagePermission =
  | { allowed: true }
  | { allowed: false; status: 400 | 403 | 404; message: string };

const deny = (status: 400 | 403 | 404, message: string): MessagePermission => ({ allowed: false, status, message });

const NOT_YET = "You can't message this user yet. Apply to their listing or send a roommate request first.";

// Decides whether senderId may start or continue a conversation with receiverId.
// Blocks and suspensions always win; a block is reported generically so the blocked
// party cannot tell they were blocked.
export async function canMessage(senderId: number, receiverId: number): Promise<MessagePermission> {
  if (senderId === receiverId) return deny(400, "You cannot message yourself");

  const [receiver] = await db
    .select({ id: users.id, isSuspended: users.isSuspended })
    .from(users)
    .where(eq(users.id, receiverId))
    .limit(1);
  if (!receiver) return deny(404, "Receiver not found");
  if (receiver.isSuspended) return deny(403, "This user is unavailable");

  if (await isBlockedEitherWay(senderId, receiverId)) return deny(403, "This user is unavailable");

  // Replying is always fine.
  const [priorMessage] = await db
    .select({ id: messages.id })
    .from(messages)
    .where(and(eq(messages.senderId, receiverId), eq(messages.receiverId, senderId)))
    .limit(1);
  if (priorMessage) return { allowed: true };

  // An application links an applicant with the listing's landlord.
  const [application] = await db
    .select({ id: applications.id })
    .from(applications)
    .innerJoin(accommodations, eq(accommodations.id, applications.accommodationId))
    .where(
      or(
        and(eq(applications.applicantId, senderId), eq(accommodations.landlordId, receiverId)),
        and(eq(applications.applicantId, receiverId), eq(accommodations.landlordId, senderId)),
      ),
    )
    .limit(1);
  if (application) return { allowed: true };

  const [request] = await db
    .select({ id: roommateRequests.id })
    .from(roommateRequests)
    .where(
      or(
        and(eq(roommateRequests.requesterId, senderId), eq(roommateRequests.targetUserId, receiverId)),
        and(eq(roommateRequests.requesterId, receiverId), eq(roommateRequests.targetUserId, senderId)),
      ),
    )
    .limit(1);
  if (request) return { allowed: true };

  // Anyone may contact the owner of a live listing.
  const [listing] = await db
    .select({ id: accommodations.id })
    .from(accommodations)
    .where(
      and(
        eq(accommodations.landlordId, receiverId),
        eq(accommodations.isActive, true),
        eq(accommodations.status, "ACTIVE"),
        eq(accommodations.listingStatus, "PUBLISHED"),
      ),
    )
    .limit(1);
  if (listing) return { allowed: true };

  return deny(403, NOT_YET);
}
