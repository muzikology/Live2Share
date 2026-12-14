import { eq } from "drizzle-orm";
import { db } from "./db";
import { accommodations, applications, roommateRequests, users } from "@shared/schema";
import { appUrl, sendEmailInBackground } from "./email/service";

type NameParts = { firstName: string; lastName: string };
const fullName = (u: NameParts) => `${u.firstName} ${u.lastName}`.trim();

async function getUser(id: number) {
  const [user] = await db.select().from(users).where(eq(users.id, id)).limit(1);
  return user && !user.isSuspended ? user : undefined;
}

// Each helper looks up what it needs, never throws, and is safe to call without awaiting.
// Idempotency keys name the event, so a retried request cannot notify twice.

export function notifyApplicationReceived(applicationId: number): void {
  void (async () => {
    const [row] = await db
      .select({ app: applications, listing: accommodations })
      .from(applications)
      .innerJoin(accommodations, eq(applications.accommodationId, accommodations.id))
      .where(eq(applications.id, applicationId))
      .limit(1);
    if (!row) return;
    const [landlord, applicant] = await Promise.all([getUser(row.listing.landlordId), getUser(row.app.applicantId)]);
    if (!landlord || !applicant) return;
    sendEmailInBackground({
      to: landlord.email,
      userId: landlord.id,
      template: "applicationReceived",
      idempotencyKey: `application-received:${applicationId}`,
      data: {
        firstName: landlord.firstName,
        applicantName: fullName(applicant),
        listingTitle: row.listing.title,
        appUrl: appUrl(`/landlord/applications/${row.listing.id}`),
      },
    });
  })().catch((e) => console.error("notifyApplicationReceived failed:", e));
}

/** Tells the applicant about a decision made by the owner. */
export function notifyApplicationStatus(applicationId: number, status: string, actorId: number): void {
  void (async () => {
    const [row] = await db
      .select({ app: applications, listing: accommodations })
      .from(applications)
      .innerJoin(accommodations, eq(applications.accommodationId, accommodations.id))
      .where(eq(applications.id, applicationId))
      .limit(1);
    if (!row || row.app.applicantId === actorId) return;
    const applicant = await getUser(row.app.applicantId);
    if (!applicant) return;
    sendEmailInBackground({
      to: applicant.email,
      userId: applicant.id,
      template: "applicationStatus",
      idempotencyKey: `application-status:${applicationId}:${status}`,
      data: {
        firstName: applicant.firstName,
        listingTitle: row.listing.title,
        status: status.toUpperCase(),
        appUrl: appUrl("/applications"),
      },
    });
  })().catch((e) => console.error("notifyApplicationStatus failed:", e));
}

export function notifyRoommateRequest(requestId: number): void {
  void (async () => {
    const [request] = await db.select().from(roommateRequests).where(eq(roommateRequests.id, requestId)).limit(1);
    if (!request) return;
    const [target, requester] = await Promise.all([getUser(request.targetUserId), getUser(request.requesterId)]);
    if (!target || !requester) return;
    sendEmailInBackground({
      to: target.email,
      userId: target.id,
      template: "roommateRequest",
      idempotencyKey: `roommate-request:${requestId}`,
      data: { firstName: target.firstName, fromName: fullName(requester), appUrl: appUrl("/roommate-requests") },
    });
  })().catch((e) => console.error("notifyRoommateRequest failed:", e));
}

export function notifyRoommateAccepted(requestId: number): void {
  void (async () => {
    const [request] = await db.select().from(roommateRequests).where(eq(roommateRequests.id, requestId)).limit(1);
    if (!request) return;
    const [requester, target] = await Promise.all([getUser(request.requesterId), getUser(request.targetUserId)]);
    if (!requester || !target) return;
    sendEmailInBackground({
      to: requester.email,
      userId: requester.id,
      template: "roommateAccepted",
      idempotencyKey: `roommate-accepted:${requestId}`,
      data: { firstName: requester.firstName, withName: fullName(target), appUrl: appUrl("/messages") },
    });
  })().catch((e) => console.error("notifyRoommateAccepted failed:", e));
}

/** Emails a landlord or agent the first time someone messages them. Later messages stay in-app. */
export function notifyNewEnquiry(senderId: number, receiverId: number): void {
  void (async () => {
    const [sender, receiver] = await Promise.all([getUser(senderId), getUser(receiverId)]);
    if (!sender || !receiver) return;
    if (!["landlord", "agent", "both"].includes(receiver.userType)) return;
    sendEmailInBackground({
      to: receiver.email,
      userId: receiver.id,
      template: "newEnquiry",
      idempotencyKey: `enquiry:${senderId}:${receiverId}`,
      data: { firstName: receiver.firstName, fromName: fullName(sender), appUrl: appUrl(`/messages/conversation/${senderId}`) },
    });
  })().catch((e) => console.error("notifyNewEnquiry failed:", e));
}
