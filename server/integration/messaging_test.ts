// Integration test: who may message whom, and how blocks and suspensions restrict messaging.
// Run with: npm run test:integration:messaging (server must be running; set API_URL for another port)

import assert from "node:assert/strict";
import bcrypt from "bcrypt";
import { db } from "../db";
import { roommateRequests, users } from "@shared/schema";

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
    password: "MsgPass123!",
    firstName: "Msg",
    lastName: tag,
    phone: "0821234567",
    userType: role,
  });
  return { ...reg, username: unique, id: reg.user.id as number };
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

const send = (token: string, receiverId: number, expected: number, content = "Hello there") =>
  call("/messages", "POST", expected, token, { receiverId, content });

async function run() {
  const landlord = await register("landlord", "owner");
  const quietLandlord = await register("landlord", "quiet"); // no live listing
  const tenantA = await register("tenant", "a");
  const tenantB = await register("tenant", "b");
  const tenantC = await register("tenant", "c");

  const listing = await call("/accommodations", "POST", 201, landlord.token, {
    title: "Messaging listing",
    description: "A listing used for messaging tests.",
    address: "9 Chat Road",
    area: "Melville",
    city: "Johannesburg",
    province: "Gauteng",
    postalCode: "2109",
    monthlyRent: 3000,
    accommodationType: "house",
    totalRooms: 1,
    availableRooms: 1,
    bathrooms: 1,
  });

  // ----- Basic validation -----
  await call("/messages", "POST", 401, undefined, { receiverId: landlord.id, content: "hi" });
  await send(tenantA.token, tenantA.id, 400);
  await send(tenantA.token, 999999999, 404);
  await call("/messages", "POST", 400, tenantA.token, { receiverId: landlord.id, content: "   " });

  // ----- Cold contact rules -----
  await send(tenantA.token, tenantB.id, 403); // strangers
  await send(tenantA.token, quietLandlord.id, 403); // landlord with no live listing
  await send(tenantA.token, landlord.id, 201); // owner of a live listing
  await send(landlord.token, tenantB.id, 403); // landlord cannot cold-message a tenant

  // Replying to someone who contacted you is allowed.
  await send(landlord.token, tenantA.id, 201);

  // An application opens the conversation for the landlord.
  await call("/applications", "POST", 201, tenantB.token, {
    accommodationId: listing.id,
    applicantId: tenantB.id,
    message: "I would like to apply for this listing please.",
    preferredMoveInDate: "2027-03-01",
    budgetRange: "R3000-R4000",
  });
  await send(landlord.token, tenantB.id, 201);

  // A roommate request opens the conversation between two tenants.
  await db.insert(roommateRequests).values({ requesterId: tenantB.id, targetUserId: tenantC.id });
  await send(tenantC.token, tenantB.id, 201);

  // ----- Blocks -----
  await call("/blocks", "POST", 201, tenantA.token, { userId: landlord.id });
  const blockedSend = await send(landlord.token, tenantA.id, 403);
  assert.equal(blockedSend.message, "This user is unavailable"); // does not reveal the block
  await send(tenantA.token, landlord.id, 403); // the blocker cannot message either
  await call(`/blocks/${landlord.id}`, "DELETE", 204, tenantA.token);
  await send(tenantA.token, landlord.id, 201);

  // ----- Suspension -----
  const admin = await createAdmin();
  const report = await call("/reports", "POST", 201, tenantA.token, { targetType: "user", targetId: tenantB.id, reason: "harassment" });
  await call(`/admin/reports/${report.id}`, "PUT", 200, admin.token, { action: "suspend_user" });
  await send(tenantC.token, tenantB.id, 403); // suspended users cannot be messaged
  await send(tenantB.token, tenantC.id, 403); // and cannot send (token is rejected)

  console.log("Messaging integration test passed");
  process.exit(0);
}

run().catch((error) => {
  console.error(error);
  process.exit(1);
});
