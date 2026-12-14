// Integration test: per-room listings and room-level applications.
// Run with: npm run test:integration:rooms (server must be running; set API_URL for another port)

import assert from "node:assert/strict";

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

async function register(role: "tenant" | "landlord", tag: string) {
  const unique = `${tag}_${Date.now()}_${Math.floor(Math.random() * 1e6)}`;
  return call("/auth/register", "POST", 201, undefined, {
    username: unique,
    email: `${unique}@example.com`,
    password: "RoomsPass123!",
    firstName: "Rooms",
    lastName: tag,
    phone: "0821234567",
    userType: role,
  });
}

const application = (accommodationId: number, extra: Record<string, unknown> = {}) => ({
  accommodationId,
  message: "I would like this room",
  preferredMoveInDate: "2027-03-01",
  budgetRange: "R3000-R4000",
  ...extra,
});

async function run() {
  const landlord = await register("landlord", "owner");
  const other = await register("landlord", "other");
  const tenantA = await register("tenant", "a");
  const tenantB = await register("tenant", "b");

  const listing = await call("/accommodations", "POST", 201, landlord.token, {
    title: "Shared house with rooms",
    description: "A house with individually rented rooms.",
    address: "5 Room Road",
    area: "Melville",
    city: "Johannesburg",
    province: "Gauteng",
    postalCode: "2109",
    monthlyRent: 3000,
    accommodationType: "house",
    totalRooms: 1,
    availableRooms: 1,
    bathrooms: 2,
  });
  const base = `/accommodations/${listing.id}/rooms`;

  // Only the owner manages rooms; input is validated.
  await call(base, "POST", 401, undefined, { name: "Room 1", monthlyRent: 3000 });
  await call(base, "POST", 403, other.token, { name: "Room 1", monthlyRent: 3000 });
  await call(base, "POST", 400, landlord.token, { name: "", monthlyRent: 3000 });
  await call(base, "POST", 400, landlord.token, { name: "Bad", monthlyRent: -5 });

  const room1 = await call(base, "POST", 201, landlord.token, { name: "Room 1", monthlyRent: 3200, sizeSqm: 12, furnished: true });
  const room2 = await call(base, "POST", 201, landlord.token, { name: "Room 2", monthlyRent: 2800 });
  assert.equal(room1.status, "available");

  // The listing counters follow the rooms.
  let detail = await call(`/accommodations/${listing.id}`);
  assert.equal(detail.totalRooms, 2);
  assert.equal(detail.availableRooms, 2);

  const publicRooms = await call(base);
  assert.deepEqual(publicRooms.map((r: any) => r.name), ["Room 1", "Room 2"]);

  // Room-listings need a valid room of that listing.
  await call("/applications", "POST", 400, tenantA.token, application(listing.id));
  await call("/applications", "POST", 400, tenantA.token, application(listing.id, { roomId: 999999 }));

  const appA = await call("/applications", "POST", 201, tenantA.token, application(listing.id, { roomId: room1.id }));
  assert.equal(appA.roomId, room1.id);
  const appB = await call("/applications", "POST", 201, tenantB.token, application(listing.id, { roomId: room1.id }));

  // Approving reserves the room; a second approval for the same room conflicts.
  await call(`/applications/${appA.id}/status`, "PATCH", 200, landlord.token, { status: "approved" });
  let rooms = await call(base);
  assert.equal(rooms.find((r: any) => r.id === room1.id).status, "reserved");
  detail = await call(`/accommodations/${listing.id}`);
  assert.equal(detail.availableRooms, 1);
  await call(`/applications/${appB.id}/status`, "PATCH", 409, landlord.token, { status: "approved" });

  // Dashboard summary reflects applications and rooms, and is landlord-only.
  await call("/landlord/summary", "GET", 401);
  await call("/landlord/summary", "GET", 403, tenantA.token);
  const summary = await call("/landlord/summary", "GET", 200, landlord.token);
  assert.equal(summary.totals.listings, 1);
  assert.equal(summary.totals.pendingApplications, 1);
  assert.equal(summary.totals.approvedApplications, 1);
  assert.equal(summary.totals.reservedRooms, 1);
  assert.equal(summary.totals.availableRooms, 1);
  assert.equal(summary.listings[0].id, listing.id);
  assert.equal((await call("/landlord/summary", "GET", 200, other.token)).totals.listings, 0);
  // Reserved rooms cannot be applied for or deleted while applications exist.
  const tenantC = await register("tenant", "c");
  await call("/applications", "POST", 409, tenantC.token, application(listing.id, { roomId: room1.id }));
  await call(`${base}/${room1.id}`, "DELETE", 409, landlord.token);

  // Cancelling the approved application releases the room.
  await call(`/applications/${appA.id}/status`, "PATCH", 200, tenantA.token, { status: "cancelled" });
  rooms = await call(base);
  assert.equal(rooms.find((r: any) => r.id === room1.id).status, "available");
  detail = await call(`/accommodations/${listing.id}`);
  assert.equal(detail.availableRooms, 2);

  // Owner can mark a room occupied and delete an unused room.
  await call(`${base}/${room2.id}`, "PUT", 200, landlord.token, { status: "occupied" });
  detail = await call(`/accommodations/${listing.id}`);
  assert.equal(detail.availableRooms, 1);
  await call(`${base}/${room2.id}`, "DELETE", 204, landlord.token);
  await call(`${base}/${room2.id}`, "DELETE", 404, landlord.token);
  await call(`${base}/${room2.id}`, "PUT", 404, landlord.token, { name: "Gone" });
  await call(`/accommodations/${listing.id}/rooms/abc`, "PUT", 400, landlord.token, { name: "x" });

  console.log("Rooms integration test passed");
}

run().catch((error) => {
  console.error("Rooms integration test failed:", error);
  process.exit(1);
});
