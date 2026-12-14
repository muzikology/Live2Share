// Integration test: optional private phone number, normalisation, and separate verification state.
// Run with: npm run test:integration:phone (server must be running; set API_URL for another port)

import assert from "node:assert/strict";
import { eq } from "drizzle-orm";
import { db } from "../db";
import { users } from "@shared/schema";
import { normalisePhone } from "../phone";
import { getSmsProvider } from "../smsProvider";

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

const registerBody = (tag: string, phone?: string | null) => {
  const unique = `${tag}_${stamp()}`;
  return {
    username: unique,
    email: `${unique}@example.com`,
    password: "PhonePass123!",
    firstName: "Phone",
    lastName: tag,
    userType: "tenant",
    ...(phone === undefined ? {} : { phone }),
  };
};

async function run() {
  // --- Normalisation (pure) ---
  assert.equal(normalisePhone("082 123 4567"), "+27821234567");
  assert.equal(normalisePhone("0821234567"), "+27821234567");
  assert.equal(normalisePhone("27821234567"), "+27821234567");
  assert.equal(normalisePhone("+27 (82) 123-4567"), "+27821234567");
  assert.equal(normalisePhone("0027821234567"), "+27821234567");
  assert.equal(normalisePhone("+44 7911 123456"), "+447911123456");
  assert.equal(normalisePhone("12345"), null);
  assert.equal(normalisePhone("abc"), null);
  assert.equal(normalisePhone("082123"), null, "too short for a South African number");
  assert.equal(normalisePhone("0821234567890"), null, "too long for a South African number");
  assert.equal(normalisePhone("7911123456"), null, "no country code and no leading zero is ambiguous");

  // --- SMS stays disabled ---
  assert.equal(getSmsProvider({}), null);
  assert.equal(getSmsProvider({ SMS_PROVIDER: "none" }), null);
  assert.throws(() => getSmsProvider({ SMS_PROVIDER: "twilio" }), /no SMS provider is installed/);

  // --- Registration: the phone is optional ---
  const without = await call("/auth/register", "POST", 201, undefined, registerBody("nophone"));
  assert.equal(without.user.phone, null);
  assert.equal(without.user.isPhoneVerified, false);
  await call("/auth/register", "POST", 201, undefined, registerBody("blank", ""));
  await call("/auth/register", "POST", 400, undefined, registerBody("badphone", "not-a-number"));

  const withPhone = await call("/auth/register", "POST", 201, undefined, registerBody("withphone", "082 123 4567"));
  assert.equal(withPhone.user.phone, "+27821234567", "stored in E.164");
  assert.equal(withPhone.user.isPhoneVerified, false, "a number is never verified by registering");
  const { token } = withPhone;
  const id = withPhone.user.id as number;

  // --- Never public ---
  const publicView = await call(`/users/${id}`);
  assert.ok(!("phone" in publicView) && !("isPhoneVerified" in publicView), "public profile has no phone fields");
  assert.ok(!JSON.stringify(publicView).includes("821234567"));

  // --- Verification state is server-controlled and reset on change ---
  await call("/users/me", "PUT", 200, token, { isPhoneVerified: true });
  assert.equal((await db.select().from(users).where(eq(users.id, id)))[0].isPhoneVerified, false, "clients cannot self-verify");

  await db.update(users).set({ isPhoneVerified: true }).where(eq(users.id, id)); // stands in for a future OTP check
  const same = await call("/users/me", "PUT", 200, token, { phone: "0821234567" });
  assert.equal(same.isPhoneVerified, true, "re-saving the same number keeps verification");

  const changed = await call("/users/me", "PUT", 200, token, { phone: "083 555 1234" });
  assert.equal(changed.phone, "+27835551234");
  assert.equal(changed.isPhoneVerified, false, "a different number must be verified again");

  await call("/users/me", "PUT", 400, token, { phone: "12" });
  assert.equal((await db.select().from(users).where(eq(users.id, id)))[0].phone, "+27835551234", "a rejected update changes nothing");

  const cleared = await call("/users/me", "PUT", 200, token, { phone: "" });
  assert.equal(cleared.phone, null, "the number can be removed");
  assert.equal(cleared.isPhoneVerified, false);

  // Email verification is a separate flag and is untouched by phone changes.
  const [row] = await db.select().from(users).where(eq(users.id, id));
  assert.equal(row.isEmailVerified, false);

  console.log("phone tests passed");
}

run().then(() => process.exit(0)).catch((error) => {
  console.error(error);
  process.exit(1);
});
