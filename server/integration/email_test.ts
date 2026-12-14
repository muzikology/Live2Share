// Integration test: email provider abstraction, idempotent sending, consent, suppression, webhooks.
// No real email is sent: the provider is a fake and Resend is exercised with a fake fetch.
// Run with: npm run test:integration:email (server must be running; set API_URL for another port)

import assert from "node:assert/strict";
import crypto from "node:crypto";
import { eq } from "drizzle-orm";
import { db } from "../db";
import { emailDeliveries, emailSuppressions, users } from "@shared/schema";
import {
  createEmailProvider,
  EmailSendError,
  ResendProvider,
  type EmailProvider,
  type OutboundEmail,
} from "../email/providers";
import { createUnsubscribeToken, sendEmail, setEmailProvider, verifyUnsubscribeToken } from "../email/service";
import { handleResendEvent, verifyWebhookSignature } from "../email/webhooks";
import { templates } from "../email/templates";

// The server signs unsubscribe links with EMAIL_UNSUBSCRIBE_SECRET or JWT_SECRET (loaded from .env),
// so the test must use the same environment rather than its own secret.
process.env.EMAIL_FROM = "Live2Share <no-reply@example.com>";

const API = `${process.env.API_URL || "http://localhost:5000"}/api`;
const stamp = () => `${Date.now()}_${Math.floor(Math.random() * 1e6)}`;

async function call(path: string, method = "GET", expected = 200, token?: string, body?: unknown) {
  const res = await fetch(`${API}${path}`, {
    method,
    headers: {
      ...(body ? { "Content-Type": "application/json" } : {}),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  assert.equal(res.status, expected, `${method} ${path} -> ${res.status} ${text}`);
  return text ? JSON.parse(text) : null;
}

async function register(tag: string) {
  const unique = `${tag}_${stamp()}`;
  const reg = await call("/auth/register", "POST", 201, undefined, {
    username: unique,
    email: `${unique}@example.com`,
    password: "EmailPass123!",
    firstName: "Mail",
    lastName: tag,
    userType: "tenant",
  });
  return { token: reg.token as string, id: reg.user.id as number, email: `${unique}@example.com` };
}

class FakeProvider implements EmailProvider {
  readonly name = "fake";
  sent: OutboundEmail[] = [];
  failWith: Error | null = null;
  async send(email: OutboundEmail) {
    if (this.failWith) throw this.failWith;
    this.sent.push(email);
    return { messageId: `msg_${this.sent.length}_${stamp()}` };
  }
}

function sign(secret: string, id: string, timestamp: string, body: string) {
  const key = Buffer.from(secret.replace(/^whsec_/, ""), "base64");
  return `v1,${crypto.createHmac("sha256", key).update(`${id}.${timestamp}.${body}`).digest("base64")}`;
}

async function run() {
  // --- Provider selection and validation ---
  assert.equal(createEmailProvider({}).name, "console");
  assert.equal(createEmailProvider({ EMAIL_PROVIDER: "console" }).name, "console");
  assert.throws(() => createEmailProvider({ EMAIL_PROVIDER: "resend" }), /RESEND_API_KEY/);
  assert.throws(() => createEmailProvider({ EMAIL_PROVIDER: "resend", RESEND_API_KEY: "re_x" }), /EMAIL_FROM/);
  assert.throws(() => createEmailProvider({ EMAIL_PROVIDER: "mailgun" }), /Unknown EMAIL_PROVIDER/);
  assert.equal(
    createEmailProvider({ EMAIL_PROVIDER: "resend", RESEND_API_KEY: "re_x", EMAIL_FROM: "a@b.co" }).name,
    "resend",
  );

  // --- Resend provider request shape and error classification (fake fetch) ---
  const requests: { url: string; init: RequestInit }[] = [];
  const okFetch = (async (url: string, init: RequestInit) => {
    requests.push({ url, init });
    return new Response(JSON.stringify({ id: "re_123" }), { status: 200 });
  }) as unknown as typeof fetch;
  const message: OutboundEmail = {
    from: "Live2Share <no-reply@example.com>",
    to: "user@example.com",
    replyTo: "help@example.com",
    subject: "Hi",
    text: "t",
    html: "<p>t</p>",
    tags: { template: "verifyEmail" },
    idempotencyKey: "key-1",
  };
  const result = await new ResendProvider("re_secret", okFetch).send(message);
  assert.equal(result.messageId, "re_123");
  assert.equal(requests[0].url, "https://api.resend.com/emails");
  const headers = requests[0].init.headers as Record<string, string>;
  assert.equal(headers.Authorization, "Bearer re_secret");
  assert.equal(headers["Idempotency-Key"], "key-1");
  const payload = JSON.parse(requests[0].init.body as string);
  assert.deepEqual(payload.to, ["user@example.com"]);
  assert.equal(payload.reply_to, "help@example.com");

  const failing = (status: number) =>
    (async () => new Response("nope", { status })) as unknown as typeof fetch;
  await assert.rejects(new ResendProvider("k", failing(503)).send(message), (e: unknown) => e instanceof EmailSendError && e.retryable);
  await assert.rejects(new ResendProvider("k", failing(429)).send(message), (e: unknown) => e instanceof EmailSendError && e.retryable);
  await assert.rejects(new ResendProvider("k", failing(422)).send(message), (e: unknown) => e instanceof EmailSendError && !e.retryable);

  // --- Templates: brand, escaping, unsubscribe link ---
  const evil = templates.newEnquiry({ firstName: "<b>x</b>", fromName: "A & B", appUrl: "https://app.example.com/m" }, {});
  assert.ok(!evil.html.includes("<b>x</b>"), "user-supplied names must be HTML-escaped");
  assert.ok(evil.text.length > 0 && evil.subject.length > 0);
  const promo = templates.marketing(
    { firstName: "Z", subject: "News", body: "Hello" },
    { unsubscribeUrl: "https://api.example.com/api/email/unsubscribe?token=abc" },
  );
  assert.ok(promo.html.includes("unsubscribe?token=abc") && promo.text.includes("unsubscribe?token=abc"));

  // --- Sending with an injected provider ---
  const fake = new FakeProvider();
  setEmailProvider(fake);
  const user = await register("mailer");

  const key = `test-verify:${stamp()}`;
  assert.equal(await sendEmail({ to: user.email, userId: user.id, template: "verifyEmail", data: { code: "123456", minutes: 15 }, idempotencyKey: key }), "sent");
  assert.equal(fake.sent.length, 1);
  assert.equal(fake.sent[0].from, process.env.EMAIL_FROM);
  assert.equal(await sendEmail({ to: user.email, userId: user.id, template: "verifyEmail", data: { code: "123456", minutes: 15 }, idempotencyKey: key }), "duplicate");
  assert.equal(fake.sent.length, 1, "same idempotency key must not send twice");

  // Activity emails honour the user's preference; security emails do not.
  await call("/email/preferences", "PUT", 200, user.token, { emailNotificationsEnabled: false });
  const activity = () => sendEmail({ to: user.email, userId: user.id, template: "newEnquiry", data: { firstName: "M", fromName: "N", appUrl: "https://x.test" }, idempotencyKey: `test-enq:${stamp()}` });
  assert.equal(await activity(), "skipped");
  assert.equal(await sendEmail({ to: user.email, userId: user.id, template: "passwordChanged", data: { firstName: "M" }, idempotencyKey: `test-pw:${stamp()}` }), "sent");
  await call("/email/preferences", "PUT", 200, user.token, { emailNotificationsEnabled: true });
  assert.equal(await activity(), "sent");

  // Marketing needs explicit consent and carries unsubscribe headers.
  const promoSend = () => sendEmail({ to: user.email, userId: user.id, template: "marketing", data: { firstName: "M", subject: "Promo", body: "Hi" }, idempotencyKey: `test-promo:${stamp()}` });
  assert.equal(await promoSend(), "skipped", "no consent, no marketing");
  const prefs = await call("/email/preferences", "PUT", 200, user.token, { marketingOptIn: true });
  assert.equal(prefs.marketingOptIn, true);
  assert.ok(prefs.marketingConsentAt, "consent timestamp is recorded");
  const before = fake.sent.length;
  assert.equal(await promoSend(), "sent");
  const promoMail = fake.sent[before];
  assert.match(promoMail.headers?.["List-Unsubscribe"] ?? "", /\/api\/email\/unsubscribe\?token=/);
  assert.equal(promoMail.headers?.["List-Unsubscribe-Post"], "List-Unsubscribe=One-Click");

  // Unsubscribe tokens: authentic ones work, tampered ones do not.
  const token = createUnsubscribeToken(user.id);
  assert.equal(verifyUnsubscribeToken(token), user.id);
  assert.equal(verifyUnsubscribeToken(token.slice(0, -2) + "xx"), null);
  assert.equal(verifyUnsubscribeToken("garbage"), null);
  await call(`/email/unsubscribe?token=bad`, "POST", 400);
  const oneClick = await call(`/email/unsubscribe?token=${encodeURIComponent(token)}`, "POST", 200);
  assert.equal(oneClick.unsubscribed, true);
  assert.equal((await call("/email/preferences", "GET", 200, user.token)).marketingOptIn, false);
  assert.equal(await promoSend(), "skipped");

  // Failures are recorded, never thrown, and a failed event can be retried with the same key.
  const retryKey = `test-retry:${stamp()}`;
  fake.failWith = new EmailSendError("permanent", false);
  const input = { to: user.email, userId: user.id, template: "verifyEmail" as const, data: { code: "654321", minutes: 15 }, idempotencyKey: retryKey };
  assert.equal(await sendEmail(input), "failed");
  const [failedRow] = await db.select().from(emailDeliveries).where(eq(emailDeliveries.idempotencyKey, retryKey));
  assert.equal(failedRow.status, "failed");
  fake.failWith = null;
  assert.equal(await sendEmail(input), "sent");

  // --- Webhooks ---
  const secret = `whsec_${Buffer.from("webhook-test-secret").toString("base64")}`;
  const body = JSON.stringify({ type: "email.bounced" });
  const now = Math.floor(Date.now() / 1000);
  const ts = String(now);
  const good = sign(secret, "evt_a", ts, body);
  assert.equal(verifyWebhookSignature(secret, { id: "evt_a", timestamp: ts, signature: good }, body, now), true);
  assert.equal(verifyWebhookSignature(secret, { id: "evt_a", timestamp: ts, signature: good }, body + " ", now), false);
  assert.equal(verifyWebhookSignature(secret, { id: "evt_b", timestamp: ts, signature: good }, body, now), false);
  assert.equal(verifyWebhookSignature(secret, { id: "evt_a", timestamp: String(now - 3600), signature: sign(secret, "evt_a", String(now - 3600), body) }, body, now), false, "stale timestamps are rejected");
  assert.equal(verifyWebhookSignature(secret, {}, body, now), false);

  const bounceTarget = `bounce_${stamp()}@example.com`;
  const evtId = `evt_${stamp()}`;
  assert.equal(await handleResendEvent(evtId, { type: "email.bounced", data: { to: [bounceTarget], bounce: { type: "Permanent" } } }), "processed");
  assert.equal(await handleResendEvent(evtId, { type: "email.bounced", data: { to: [bounceTarget] } }), "duplicate");
  const [suppressed] = await db.select().from(emailSuppressions).where(eq(emailSuppressions.email, bounceTarget));
  assert.equal(suppressed?.reason, "bounced");
  const sentBefore = fake.sent.length;
  assert.equal(await sendEmail({ to: bounceTarget, template: "verifyEmail", data: { code: "111111", minutes: 15 }, idempotencyKey: `test-sup:${stamp()}` }), "suppressed");
  assert.equal(fake.sent.length, sentBefore, "suppressed addresses receive nothing");

  const softTarget = `soft_${stamp()}@example.com`;
  await handleResendEvent(`evt_${stamp()}`, { type: "email.bounced", data: { to: [softTarget], bounce: { type: "Transient" } } });
  assert.equal((await db.select().from(emailSuppressions).where(eq(emailSuppressions.email, softTarget))).length, 0, "transient bounces are not suppressed");

  const complaintTarget = `spam_${stamp()}@example.com`;
  await handleResendEvent(`evt_${stamp()}`, { type: "email.complained", data: { to: [complaintTarget] } });
  assert.equal((await db.select().from(emailSuppressions).where(eq(emailSuppressions.email, complaintTarget)))[0]?.reason, "complained");

  // Delivery status is updated from provider events.
  const [sentRow] = await db.select().from(emailDeliveries).where(eq(emailDeliveries.idempotencyKey, key));
  await handleResendEvent(`evt_${stamp()}`, { type: "email.delivered", data: { email_id: sentRow.providerMessageId! } });
  assert.equal((await db.select().from(emailDeliveries).where(eq(emailDeliveries.idempotencyKey, key)))[0].status, "delivered");

  // --- HTTP surface of the running server ---
  await call("/email/preferences", "GET", 401);
  await call("/email/preferences", "PUT", 400, user.token, {});
  assert.equal((await fetch(`${API}/email/unsubscribe?token=nope`)).status, 400);
  const hook = await fetch(`${API}/webhooks/resend`, { method: "POST", body: "{}", headers: { "Content-Type": "application/json" } });
  assert.ok([401, 503].includes(hook.status), `unsigned webhook must be refused, got ${hook.status}`);

  // The existing auth flow still works end to end through the new pipeline (dev code is returned).
  const fresh = await register("verifier");
  const sendRes = await call("/auth/send-verification-email", "POST", 200, fresh.token);
  assert.ok(sendRes.code, "non-production responses still include the code for testing");
  await call("/auth/verify-email", "POST", 200, fresh.token, { code: sendRes.code });
  const [verified] = await db.select().from(users).where(eq(users.id, fresh.id));
  assert.equal(verified.isEmailVerified, true);

  setEmailProvider(null);
  console.log("email tests passed");
}

run().then(() => process.exit(0)).catch((error) => {
  console.error(error);
  process.exit(1);
});
