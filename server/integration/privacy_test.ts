// Integration test: privacy and application guard rails.
// Run with: npm run test:integration:privacy (server must be running with a seeded database;
// set API_URL to the server origin, e.g. http://localhost:5001, to target another port)

import assert from "node:assert/strict";

const API = `${process.env.API_URL || "http://localhost:5000"}/api`;

async function call(path: string, method: string, expected: number, token?: string, body?: unknown) {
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
    password: "PrivacyPass123!",
    firstName: "Privacy",
    lastName: tag,
    phone: "0821234567",
    userType: role,
  });
}

const listing = (overrides: Record<string, unknown> = {}) => ({
  title: "Privacy test room",
  description: "A room used by the privacy integration test.",
  address: "12 Secret Street",
  area: "Melville",
  city: "Johannesburg",
  province: "Gauteng",
  postalCode: "2109",
  latitude: -26.17654321,
  longitude: 28.00123456,
  monthlyRent: 4500,
  accommodationType: "house",
  totalRooms: 3,
  availableRooms: 1,
  bathrooms: 1,
  ...overrides,
});

async function run() {
  const landlord = await register("landlord", "owner");
  const tenant = await register("tenant", "seeker");
  const other = await register("landlord", "other");

  const created = await call("/accommodations", "POST", 201, landlord.token, listing());
  const id = created.id;

  // Public listing detail hides contact data and the exact address.
  const publicView = await call(`/accommodations/${id}`, "GET", 200);
  assert.equal(publicView.address, "Melville, Johannesburg");
  assert.equal(publicView.latitude, "-26.18");
  assert.equal(publicView.landlord.email, undefined);
  assert.equal(publicView.landlord.phone, undefined);

  // The owner still sees the exact address.
  const ownerView = await call(`/accommodations/${id}`, "GET", 200, landlord.token);
  assert.equal(ownerView.address, "12 Secret Street");

  // Search results are redacted too.
  const search = await call("/accommodations?city=Johannesburg", "GET", 200);
  const found = search.find((row: { id: number }) => row.id === id);
  assert.ok(found, "listing appears in search");
  assert.equal(found.address, "Melville, Johannesburg");

  // Residents endpoint never returns dates of birth.
  const residents = await call(`/accommodations/${id}/roommates`, "GET", 200);
  for (const resident of residents) assert.equal(resident.user.dateOfBirth, undefined);

  // Unpublished/removed listings are invisible to everyone but the owner.
  await call(`/accommodations/${id}`, "DELETE", 200, landlord.token);
  await call(`/accommodations/${id}`, "GET", 404);
  await call(`/accommodations/${id}`, "GET", 404, other.token);
  await call(`/accommodations/${id}/roommates`, "GET", 404);
  await call(`/accommodations/${id}`, "GET", 200, landlord.token);

  // Application rules.
  const open = await call("/accommodations", "POST", 201, landlord.token, listing({ title: "Application test room" }));
  const application = {
    accommodationId: open.id,
    message: "I would like to apply.",
    preferredMoveInDate: new Date(Date.now() + 30 * 86400000).toISOString(),
    budgetRange: "4000-5000",
  };
  await call("/applications", "POST", 400, landlord.token, application); // own listing
  await call("/applications", "POST", 201, tenant.token, application);
  await call("/applications", "POST", 409, tenant.token, application); // duplicate
  await call("/applications", "POST", 404, tenant.token, { ...application, accommodationId: id }); // removed

  // Applicant details shown to the landlord exclude contact and identity data.
  const applications = await call(`/accommodations/${open.id}/applications`, "GET", 200, landlord.token);
  assert.equal(applications.length, 1);
  for (const field of ["email", "phone", "dateOfBirth", "studentId", "verificationDocuments", "emergencyContactPhone", "password"]) {
    assert.equal(applications[0].applicant[field], undefined, `applicant.${field} must not be exposed`);
  }
  // Other landlords cannot read someone else's applicants.
  assert.deepEqual(await call(`/accommodations/${open.id}/applications`, "GET", 200, other.token), []);

  // Landlord tenant-matches do not leak contact details.
  const matches = await call(`/accommodations/${open.id}/tenant-matches`, "GET", 200, landlord.token);
  for (const entry of matches.matches) {
    assert.equal(entry.tenant.email, undefined);
    assert.equal(entry.tenant.phone, undefined);
  }

  // /users/search is reachable and returns public profile fields only.
  const users = await call("/users/search", "GET", 200, tenant.token);
  for (const user of users) {
    for (const field of ["email", "phone", "dateOfBirth", "verificationDocuments", "password"]) {
      assert.equal(user[field], undefined, `users/search must not expose ${field}`);
    }
  }

  // Application lifecycle.
  const [mine] = await call("/applications/mine", "GET", 200, tenant.token);
  assert.equal(mine.status, "pending");
  const appId = mine.id;
  await call(`/applications/${appId}/status`, "PATCH", 400, landlord.token, { status: "bogus" });
  await call(`/applications/${appId}/status`, "PATCH", 404, other.token, { status: "approved" });
  await call(`/applications/${appId}/status`, "PATCH", 409, tenant.token, { status: "approved" }); // applicants cannot approve

  // Before approval the tenant sees only the area.
  assert.equal((await call(`/accommodations/${open.id}`, "GET", 200, tenant.token)).addressDisclosed, false);
  assert.equal((await call(`/accommodations/${open.id}`, "GET", 200, tenant.token)).address, "Melville, Johannesburg");

  const approved = await call(`/applications/${appId}/status`, "PATCH", 200, landlord.token, { status: "approved" });
  assert.equal(approved.status, "approved");
  await call(`/applications/${appId}/status`, "PATCH", 409, landlord.token, { status: "rejected" }); // already decided

  // After approval the applicant (and only the applicant) gets the exact address.
  const disclosed = await call(`/accommodations/${open.id}`, "GET", 200, tenant.token);
  assert.equal(disclosed.addressDisclosed, true);
  assert.equal(disclosed.address, "12 Secret Street");
  assert.equal(disclosed.sourceOwnerId ?? null, null);
  assert.equal((await call(`/accommodations/${open.id}`, "GET", 200)).address, "Melville, Johannesburg");

  const cancelled = await call(`/applications/${appId}/status`, "PATCH", 200, tenant.token, { status: "cancelled" });
  assert.equal(cancelled.status, "cancelled");
  assert.equal((await call(`/accommodations/${open.id}`, "GET", 200, tenant.token)).address, "Melville, Johannesburg");
  await call("/applications", "POST", 201, tenant.token, application); // may re-apply after cancelling

  console.log("Privacy integration test passed");
}

run().catch((error) => {
  console.error("Privacy integration test failed:", error);
  process.exit(1);
});
