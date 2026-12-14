import crypto from "crypto";
import express, { Router } from "express";
import { eq } from "drizzle-orm";
import { db } from "../db";
import { emailWebhookEvents } from "@shared/schema";
import { setDeliveryStatusByMessageId, suppressAddress } from "./service";

const TOLERANCE_SECONDS = 5 * 60;

/**
 * Verifies a Resend (Svix) webhook signature: HMAC-SHA256 over `${id}.${timestamp}.${body}`
 * keyed with the base64 part of the `whsec_` secret.
 */
export function verifyWebhookSignature(
  secret: string,
  headers: { id?: string; timestamp?: string; signature?: string },
  rawBody: string,
  nowSeconds = Math.floor(Date.now() / 1000),
): boolean {
  const { id, timestamp, signature } = headers;
  if (!id || !timestamp || !signature) return false;
  const ts = Number(timestamp);
  if (!Number.isFinite(ts) || Math.abs(nowSeconds - ts) > TOLERANCE_SECONDS) return false;

  const key = Buffer.from(secret.replace(/^whsec_/, ""), "base64");
  const expected = crypto.createHmac("sha256", key).update(`${id}.${timestamp}.${rawBody}`).digest("base64");

  // The header holds space-separated "v1,<sig>" entries.
  return signature.split(" ").some((entry) => {
    const [version, sig] = entry.split(",");
    if (version !== "v1" || !sig) return false;
    const a = Buffer.from(sig);
    const b = Buffer.from(expected);
    return a.length === b.length && crypto.timingSafeEqual(a, b);
  });
}

interface ResendEvent {
  type: string;
  data?: { email_id?: string; to?: string[] | string; bounce?: { type?: string } };
}

export async function handleResendEvent(eventId: string, event: ResendEvent): Promise<"processed" | "duplicate"> {
  const [seen] = await db.select().from(emailWebhookEvents).where(eq(emailWebhookEvents.eventId, eventId)).limit(1);
  if (seen) return "duplicate";

  const messageId = event.data?.email_id;
  const recipients = ([] as string[]).concat(event.data?.to ?? []);

  switch (event.type) {
    case "email.delivered":
      if (messageId) await setDeliveryStatusByMessageId(messageId, "delivered");
      break;
    case "email.delivery_delayed":
      if (messageId) await setDeliveryStatusByMessageId(messageId, "delayed");
      break;
    case "email.bounced": {
      // Only permanent bounces are suppressed; a full mailbox or transient failure is not.
      const permanent = !event.data?.bounce?.type || event.data.bounce.type.toLowerCase() === "permanent";
      if (messageId) await setDeliveryStatusByMessageId(messageId, "bounced", event.data?.bounce?.type);
      if (permanent) for (const to of recipients) await suppressAddress(to, "bounced");
      break;
    }
    case "email.complained":
      if (messageId) await setDeliveryStatusByMessageId(messageId, "complained");
      for (const to of recipients) await suppressAddress(to, "complained");
      break;
    case "email.failed":
      if (messageId) await setDeliveryStatusByMessageId(messageId, "failed", "provider reported failure");
      break;
    default:
      break;
  }
  // Recorded after processing (the handlers above are idempotent), so a failed attempt is retried.
  await db.insert(emailWebhookEvents).values({ eventId, type: event.type }).onConflictDoNothing();
  return "processed";
}

/** Must be mounted before express.json() because the signature covers the raw body. */
export function createWebhookRouter(getSecret: () => string | undefined = () => process.env.RESEND_WEBHOOK_SECRET): Router {
  const router = Router();
  router.post("/", express.raw({ type: "*/*", limit: "256kb" }), async (req, res) => {
    const secret = getSecret();
    if (!secret) return res.status(503).json({ message: "Webhook not configured" });

    const rawBody = Buffer.isBuffer(req.body) ? req.body.toString("utf8") : "";
    const ok = verifyWebhookSignature(
      secret,
      {
        id: req.header("svix-id"),
        timestamp: req.header("svix-timestamp"),
        signature: req.header("svix-signature"),
      },
      rawBody,
    );
    if (!ok) return res.status(401).json({ message: "Invalid signature" });

    try {
      const result = await handleResendEvent(req.header("svix-id")!, JSON.parse(rawBody) as ResendEvent);
      return res.json({ received: true, result });
    } catch (error) {
      console.error("Email webhook error:", error);
      // A 500 makes the provider retry; the event id is only recorded once processing starts.
      return res.status(500).json({ message: "Webhook processing failed" });
    }
  });
  return router;
}
