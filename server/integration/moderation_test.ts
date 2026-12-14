// Integration test: blocks, reports, admin moderation and suspension.
// Run with: npm run test:integration:moderation (server must be running; set API_URL for another port)

import assert from "node:assert/strict";
import bcrypt from "bcrypt";
import { eq } from "drizzle-orm";
import { db } from "../db";
import { users } from "@shared/schema";

const API = `${process.env.API_URL || "http://localhost:5000"}/api`;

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

const stamp = () => `${Date.now()}_${Math.floor(Math.random() * 1e6)}`;

async function register(role: "tenant" | "landlord", tag: string) {
  const unique = `${tag}_${stamp()}`;
  const reg = await call("/auth/register", "POST", 201, undefined, {
    username: unique,
    email: `${unique}@example.com`,
    password: "ModPass123!",
    firstName: "Mod",
    lastName: tag,
    phone: "0821234567",
    userType: role,
  });
  return { ...reg, username: unique };
}

async function createAdmin() {
  const unique = `admin_${stamp()}`;
  await db.insert(users).values({
    username: unique,
    email: `${unique}@example.com`,
    password: await bcrypt.hash("AdminPass123!", 10),
    firstName: "Site",
    lastName: "Admin",
    userType: "admin",
  });
  return call("/auth/login", "POST", 200, undefined, { identifier: unique, password: "AdminPass123!" });
}

async function run() {
  const admin = await createAdmin();
  const landlord = await register("landlord", "owner");
  const tenant = await register("tenant", "reporter");
  const troll = await register("tenant", "troll");

  const listing = await call("/accommodations", "POST", 201, landlord.token, {
    title: "Suspicious listing",
    description: "Too good to be true.",
    address: "1 Scam Street",
    area: "Melville",
    city: "Johannesburg",
    province: "Gauteng",
    postalCode: "2109",
    monthlyRent: 1000,
    accommodationType: "house",
    totalRooms: 1,
    availableRooms: 1,
    bathrooms: 1,
  });

  // ----- Blocks -----
  await call("/blocks", "GET", 401);
  await call("/blocks", "POST", 400, tenant.token, { userId: tenant.user.id });
  await call("/blocks", "POST", 404, tenant.token, { userId: 999999999 });
  await call("/blocks", "POST", 201, tenant.token, { userId: troll.user.id });
  await call("/blocks", "POST", 201, tenant.token, { userId: troll.user.id }); // idempotent
  let blocks = await call("/blocks", "GET", 200, tenant.token);
  assert.equal(blocks.length, 1);
  assert.equal(blocks[0].userId, troll.user.id);
  await call(`/blocks/${troll.user.id}`, "DELETE", 204, tenant.token);
  blocks = await call("/blocks", "GET", 200, tenant.token);
  assert.equal(blocks.length, 0);

  // ----- Reports -----
  await call("/reports", "POST", 401, undefined, { targetType: "listing", targetId: listing.id, reason: "scam" });
  await call("/reports", "POST", 400, tenant.token, { targetType: "listing", targetId: listing.id, reason: "bogus" });
  await call("/reports", "POST", 404, tenant.token, { targetType: "listing", targetId: 999999999, reason: "scam" });
  await call("/reports", "POST", 400, landlord.token, { targetType: "listing", targetId: listing.id, reason: "scam" });
  await call("/reports", "POST", 400, tenant.token, { targetType: "user", targetId: tenant.user.id, reason: "other" });

  const listingReport = await call("/reports", "POST", 201, tenant.token, {
    targetType: "listing", targetId: listing.id, reason: "scam", details: "Asked me to pay a deposit before viewing",
  });
  await call("/reports", "POST", 409, tenant.token, { targetType: "listing", targetId: listing.id, reason: "scam" });
  const userReport = await call("/reports", "POST", 201, tenant.token, {
    targetType: "user", targetId: troll.user.id, reason: "harassment",
  });

  // ----- Admin access -----
  await call("/admin/reports", "GET", 403, tenant.token);
  await call("/admin/reports", "GET", 401);
  const open = await call("/admin/reports", "GET", 200, admin.token);
  assert.ok(open.some((r: any) => r.id === listingReport.id));
  assert.ok(open.some((r: any) => r.id === userReport.id));

  // A listing report cannot suspend a user and vice versa.
  await call(`/admin/reports/${listingReport.id}`, "PUT", 400, admin.token, { action: "suspend_user" });
  await call(`/admin/reports/${userReport.id}`, "PUT", 400, admin.token, { action: "suspend_listing" });
  await call(`/admin/reports/${listingReport.id}`, "PUT", 403, tenant.token, { action: "dismiss" });

  // ----- Listing suspension hides it publicly and records the action -----
  await call(`/accommodations/${listing.id}`, "GET", 200);
  await call(`/admin/reports/${listingReport.id}`, "PUT", 200, admin.token, { action: "suspend_listing", note: "Confirmed scam" });
  await call(`/accommodations/${listing.id}`, "GET", 404);
  const search = await call(`/accommodations/search?limit=100`);
  assert.ok(!search.results.some((r: any) => r.id === listing.id), "suspended listing must not appear in search");
  await call(`/admin/reports/${listingReport.id}`, "PUT", 409, admin.token, { action: "dismiss" });

  await call(`/admin/listings/${listing.id}/restore`, "POST", 200, admin.token);
  await call(`/accommodations/${listing.id}`, "GET", 200);
  await call(`/admin/listings/${listing.id}/restore`, "POST", 404, admin.token); // no longer suspended

  // ----- User suspension takes effect immediately -----
  await call("/blocks", "GET", 200, troll.token);
  await call(`/admin/reports/${userReport.id}`, "PUT", 200, admin.token, { action: "suspend_user", note: "Harassment" });
  await call("/blocks", "GET", 403, troll.token); // existing token is rejected
  await call("/auth/login", "POST", 403, undefined, { identifier: troll.username, password: "ModPass123!" });
  await call(`/admin/users/${troll.user.id}/restore`, "POST", 200, admin.token);
  await call("/auth/login", "POST", 200, undefined, { identifier: troll.username, password: "ModPass123!" });
  await call("/blocks", "GET", 200, troll.token);

  // Admins cannot be suspended through a report.
  const adminRow = (await db.select().from(users).where(eq(users.userType, "admin")).limit(1))[0];
  const adminReport = await call("/reports", "POST", 201, tenant.token, { targetType: "user", targetId: adminRow.id, reason: "other" });
  await call(`/admin/reports/${adminReport.id}`, "PUT", 400, admin.token, { action: "suspend_user" });
  await call(`/admin/reports/${adminReport.id}`, "PUT", 200, admin.token, { action: "dismiss" });

  // ----- Audit trail -----
  const actions = await call("/admin/moderation-actions", "GET", 200, admin.token);
  const kinds = actions.map((a: any) => a.action);
  for (const expected of ["suspend_listing", "restore_listing", "suspend_user", "restore_user", "dismiss_report"]) {
    assert.ok(kinds.includes(expected), `missing moderation action ${expected}`);
  }
  const dismissed = await call("/admin/reports?status=dismissed", "GET", 200, admin.token);
  assert.ok(dismissed.some((r: any) => r.id === adminReport.id));

  console.log("Moderation integration test passed");
  process.exit(0);
}

run().catch((error) => {
  console.error(error);
  process.exit(1);
});
