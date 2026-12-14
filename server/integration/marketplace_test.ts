import assert from "node:assert/strict";

const base = `${process.env.API_URL || "http://localhost:5000"}/api`;
const runId = Date.now();

async function call(path: string, method: string, status: number, token?: string, data?: unknown) {
  const res = await fetch(`${base}${path}`, {
    method,
    headers: {
      "Content-Type": "application/json",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: data === undefined ? undefined : JSON.stringify(data),
  });
  assert.equal(res.status, status, `${method} ${path}: ${await res.clone().text()}`);
  return status === 204 ? null : res.json();
}

function register(name: string, userType = "tenant") {
  return call("/auth/register", "POST", 201, undefined, {
    username: `${name}_${runId}`, email: `${name}_${runId}@example.com`,
    password: "TestAccount123!", firstName: name, lastName: "Tester", phone: "0115550101", userType,
  });
}

function assertPublic(user: Record<string, unknown>, id: number) {
  assert.equal(user.id, id);
  for (const key of ["email", "phone", "password", "dateOfBirth", "gender",
    "verificationDocuments", "emergencyContactPhone", "monthlyBudget", "moveInDate"]) {
    assert.ok(!(key in user), `Public profile must not include ${key}`);
  }
}

async function run() {
  const a = await register("first");
  const b = await register("second");
  const landlord = await register("owner", "landlord");
  const detail = `/roommates/compatibility/${b.user.id}`;
  assert.equal((await call("/auth/me", "GET", 200, a.token)).email, a.user.email);
  assert.equal((await call(detail, "GET", 200, a.token)).score, null);
  assert.equal((await call("/roommates/potential", "GET", 200, a.token))
    .find((match: any) => match.user.id === b.user.id).compatibilityScore, null);
  await call(`/roommates/compatibility/${landlord.user.id}`, "GET", 404, a.token);
  await call("/roommates/potential?minCompatibility=101", "GET", 400, a.token);

  await call("/users/me/preferences", "PUT", 201, a.token, {
    monthlyBudget: 4000, preferredCity: "Johannesburg", preferredSuburbs: ["Braamfontein"],
    moveInDate: "2027-01-15",
  });
  await call("/users/me/preferences", "PUT", 201, b.token, {
    monthlyBudget: 5000, preferredCity: " johannesburg ", preferredSuburbs: ["braamfontein"],
    moveInDate: "2027-01-15",
  });
  assert.equal((await call("/users/me/preferences", "GET", 200, a.token)).monthlyBudget, "4000.00");
  const breakdown = await call(detail, "GET", 200, a.token);
  assertPublic(breakdown.user, b.user.id);
  assertPublic(await call(`/users/${b.user.id}`, "GET", 200), b.user.id);
  assert.equal(breakdown.factors.find((f: any) => f.key === "budget").score, 80);
  assert.equal(breakdown.factors.find((f: any) => f.key === "location").score, 100);
  assert.equal(breakdown.factors.find((f: any) => f.key === "moveIn").score, 100);
  assert.equal(breakdown.factors.find((f: any) => f.key === "lifestyle").score, null);
  assert.ok(breakdown.score < 100);
  assert.ok(breakdown.reasons.includes("Location is a strong match"));
  assert.ok(breakdown.reasons.includes("Move-in date is a strong match"));
  assert.ok(breakdown.missing.includes("Lifestyle"));
  assert.ok(Array.isArray(breakdown.concerns));
  const match = (await call("/roommates/potential?minCompatibility=80", "GET", 200, a.token))
    .find((result: any) => result.user.id === b.user.id);
  assertPublic(match.user, b.user.id);
  assert.equal(match.compatibilityScore, breakdown.score);

  await call("/blocks", "POST", 201, b.token, { userId: a.user.id });
  await call(detail, "GET", 404, a.token);
  assert.ok(!(await call("/roommates/potential", "GET", 200, a.token)).some((m: any) => m.user.id === b.user.id));
  await call(`/blocks/${a.user.id}`, "DELETE", 204, b.token);
  await call(detail, "GET", 200, a.token);
  const request = await call("/roommates/requests", "POST", 201, a.token, { targetUserId: b.user.id });
  assert.equal(request.compatibilityScore, breakdown.score);
  const [sent] = await call("/roommates/requests/sent", "GET", 200, a.token);
  const [received] = await call("/roommates/requests/received", "GET", 200, b.token);
  assertPublic(sent.receiver, b.user.id);
  assertPublic(received.sender, a.user.id);
  assert.equal(received.id, request.id);
  const accepted = await call(`/roommates/requests/${request.id}/accept`, "PUT", 200, b.token);
  assert.equal(accepted.status, "accepted");

  await call("/users/me", "PUT", 200, a.token, {
    lifestyle: ["Quiet"], sleepSchedule: "early", cleanlinessLevel: 8,
  });
  await call("/users/me", "PUT", 200, b.token, {
    lifestyle: ["quiet"], sleepSchedule: "late", cleanlinessLevel: 8,
  });
  const updated = await call(detail, "GET", 200, a.token);
  assert.equal((await call("/auth/me", "GET", 200, a.token)).sleepSchedule, "early");
  assert.equal(updated.factors.find((f: any) => f.key === "lifestyle").score, 100);
  assert.equal(updated.factors.find((f: any) => f.key === "cleanliness").score, 100);
  assert.equal(updated.factors.find((f: any) => f.key === "routine").score, 0);

  const city = `Test City ${runId}`;
  const listing = {
    title: "Test rental", description: "Test accommodation details", address: "100 Test Street",
    area: "Test suburb", city, province: "Gauteng", postalCode: "2000", monthlyRent: 5000,
    accommodationType: "apartment", availableRooms: 1, totalRooms: 2, bathrooms: 1,
  };
  await call("/accommodations", "POST", 201, landlord.token, listing);
  const room = await call("/accommodations", "POST", 201, landlord.token, { ...listing, isShared: true });
  const search = `/accommodations/search?city=${encodeURIComponent(city)}`;
  assert.equal((await call(search, "GET", 200)).results.length, 2);
  assert.deepEqual((await call(`${search}&roomsOnly=true`, "GET", 200))
    .results.map((result: any) => result.id), [room.id]);
  console.log("Marketplace integration passed");
}

run().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
