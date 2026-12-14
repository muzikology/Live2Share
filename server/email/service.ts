import crypto from "crypto";
import { and, eq } from "drizzle-orm";
import { db } from "../db";
import { emailDeliveries, emailSuppressions, users } from "@shared/schema";
import {
  createEmailProvider,
  EmailSendError,
  type EmailCategory,
  type EmailProvider,
} from "./providers";
import { templates, type TemplateMap, type TemplateName } from "./templates";

export type SendStatus = "sent" | "failed" | "duplicate" | "suppressed" | "skipped";

// Account and security messages are always sent. Everything else honours the user's preferences.
const ALWAYS_SEND: TemplateName[] = ["verifyEmail", "passwordReset", "passwordChanged"];

let provider: EmailProvider | null = null;

export function getEmailProvider(): EmailProvider {
  if (!provider) {
    provider = createEmailProvider();
    if (process.env.NODE_ENV === "production" && provider.name === "console") {
      console.warn("EMAIL_PROVIDER is not configured: emails are NOT being delivered.");
    }
  }
  return provider;
}

/** Test hook: swap the provider. Pass null to rebuild from the environment. */
export function setEmailProvider(next: EmailProvider | null): void {
  provider = next;
}

export function publicApiUrl(): string {
  return (process.env.PUBLIC_API_URL || process.env.FRONTEND_URL || `http://localhost:${process.env.PORT || 5000}`).replace(/\/$/, "");
}

export function appUrl(path = ""): string {
  const base = (process.env.APP_BASE_URL || process.env.FRONTEND_URL || "http://localhost:3000").replace(/\/$/, "");
  return `${base}${path}`;
}

function unsubscribeSecret(): string {
  const secret = process.env.EMAIL_UNSUBSCRIBE_SECRET || process.env.JWT_SECRET;
  if (!secret) throw new Error("EMAIL_UNSUBSCRIBE_SECRET or JWT_SECRET is required for unsubscribe links");
  return secret;
}

export function createUnsubscribeToken(userId: number): string {
  const payload = Buffer.from(String(userId)).toString("base64url");
  const sig = crypto.createHmac("sha256", unsubscribeSecret()).update(payload).digest("base64url");
  return `${payload}.${sig}`;
}

/** Returns the user id when the token is authentic, otherwise null. */
export function verifyUnsubscribeToken(token: string): number | null {
  const [payload, sig] = token.split(".");
  if (!payload || !sig) return null;
  const expected = crypto.createHmac("sha256", unsubscribeSecret()).update(payload).digest("base64url");
  const a = Buffer.from(sig);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
  const id = Number(Buffer.from(payload, "base64url").toString());
  return Number.isInteger(id) && id > 0 ? id : null;
}

export function normaliseEmail(email: string): string {
  return email.trim().toLowerCase();
}

export interface SendOptions<K extends TemplateName> {
  to: string;
  template: K;
  data: TemplateMap[K];
  /** Identifies the event being notified. The same key never sends twice. */
  idempotencyKey: string;
  userId?: number;
}

function senderFor(category: EmailCategory): { from: string; replyTo?: string } {
  const from =
    category === "marketing"
      ? process.env.EMAIL_MARKETING_FROM || process.env.EMAIL_FROM || process.env.FROM_EMAIL
      : process.env.EMAIL_FROM || process.env.FROM_EMAIL;
  return {
    from: from || "Live2Share <no-reply@localhost>",
    replyTo: process.env.EMAIL_REPLY_TO || undefined,
  };
}

async function setStatus(id: number, status: string, extra: { providerMessageId?: string; error?: string | null } = {}) {
  await db
    .update(emailDeliveries)
    .set({ status, updatedAt: new Date(), ...extra })
    .where(eq(emailDeliveries.id, id));
}

/**
 * Renders and sends one email. Never throws: failures are recorded and reported through the
 * returned status so callers (request handlers) are not broken by an email outage.
 */
export async function sendEmail<K extends TemplateName>(options: SendOptions<K>): Promise<SendStatus> {
  const to = normaliseEmail(options.to);
  const category: EmailCategory = options.template === "marketing" ? "marketing" : "transactional";

  try {
    const active = getEmailProvider();
    const [suppressed] = await db.select().from(emailSuppressions).where(eq(emailSuppressions.email, to)).limit(1);

    let skipReason: string | null = null;
    if (options.userId !== undefined && !ALWAYS_SEND.includes(options.template)) {
      const [user] = await db.select().from(users).where(eq(users.id, options.userId)).limit(1);
      if (!user) skipReason = "user not found";
      else if (category === "marketing" && !user.marketingOptIn) skipReason = "no marketing consent";
      else if (category === "transactional" && !user.emailNotificationsEnabled) skipReason = "notifications disabled";
    } else if (category === "marketing") {
      skipReason = "marketing requires a user with consent";
    }

    const earlyStatus: SendStatus | null = suppressed ? "suppressed" : skipReason ? "skipped" : null;
    const inserted = await db
      .insert(emailDeliveries)
      .values({
        idempotencyKey: options.idempotencyKey,
        userId: options.userId ?? null,
        toEmail: to,
        template: options.template,
        category,
        provider: active.name,
        status: earlyStatus ?? "queued",
        error: skipReason,
      })
      .onConflictDoNothing()
      .returning();

    let row = inserted[0];
    if (!row) {
      const [existing] = await db.select().from(emailDeliveries).where(eq(emailDeliveries.idempotencyKey, options.idempotencyKey)).limit(1);
      if (!existing || existing.status !== "failed") return "duplicate";
      row = existing; // a previous attempt failed: allow a retry of the same event
      await setStatus(row.id, "queued", { error: null });
    }
    if (earlyStatus) return earlyStatus;

    const unsubscribeUrl =
      category === "marketing" && options.userId !== undefined
        ? `${publicApiUrl()}/api/email/unsubscribe?token=${encodeURIComponent(createUnsubscribeToken(options.userId))}`
        : undefined;
    const render = templates[options.template] as (d: unknown, e: { unsubscribeUrl?: string }) => ReturnType<(typeof templates)["verifyEmail"]>;
    const content = render(options.data, { unsubscribeUrl });
    const sender = senderFor(category);

    const message = {
      ...sender,
      to,
      subject: content.subject,
      text: content.text,
      html: content.html,
      headers: unsubscribeUrl
        ? { "List-Unsubscribe": `<${unsubscribeUrl}>`, "List-Unsubscribe-Post": "List-Unsubscribe=One-Click" }
        : undefined,
      tags: { template: options.template, category },
      idempotencyKey: options.idempotencyKey,
    };

    let lastError: unknown;
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        const result = await active.send(message);
        await setStatus(row.id, "sent", { providerMessageId: result.messageId, error: null });
        return "sent";
      } catch (error) {
        lastError = error;
        const retryable = error instanceof EmailSendError ? error.retryable : false;
        if (!retryable) break;
        await new Promise((resolve) => setTimeout(resolve, 400));
      }
    }
    console.error(`Email "${options.template}" to ${to} failed:`, (lastError as Error)?.message);
    await setStatus(row.id, "failed", { error: String((lastError as Error)?.message ?? lastError).slice(0, 500) });
    return "failed";
  } catch (error) {
    console.error("Email pipeline error:", error);
    return "failed";
  }
}

/** Fire-and-forget wrapper for request handlers. */
export function sendEmailInBackground<K extends TemplateName>(options: SendOptions<K>): void {
  void sendEmail(options).catch((error) => console.error("Background email failed:", error));
}

export async function suppressAddress(email: string, reason: "bounced" | "complained"): Promise<void> {
  await db
    .insert(emailSuppressions)
    .values({ email: normaliseEmail(email), reason })
    .onConflictDoNothing();
}

export async function setDeliveryStatusByMessageId(messageId: string, status: string, error?: string) {
  await db
    .update(emailDeliveries)
    .set({ status, error: error ?? null, updatedAt: new Date() })
    .where(and(eq(emailDeliveries.providerMessageId, messageId)));
}
