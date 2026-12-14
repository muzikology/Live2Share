// Integration test: health probe, error handling and id validation.
// Run with: npm run test:integration:hardening (server must be running)

import assert from "node:assert/strict";

const API = `${process.env.API_URL || "http://localhost:5000"}/api`;

async function status(path: string, init?: RequestInit) {
  const res = await fetch(`${API}${path}`, init);
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}

async function run() {
  assert.deepEqual(await status("/health"), { status: 200, body: { status: "ok" } });

  // Invalid or expired tokens are 401 so clients know to re-authenticate.
  const badToken = await status("/messages/conversations", { headers: { Authorization: "Bearer not-a-token" } });
  assert.equal(badToken.status, 401);
  assert.equal((await status("/messages/conversations")).status, 401);

  // Malformed JSON is a client error and never exposes internals.
  const badJson = await status("/auth/login", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: "{not json",
  });
  assert.equal(badJson.status, 400);
  assert.equal(badJson.body.message, "Invalid JSON body");

  // Non-numeric and non-positive ids are rejected before reaching the database.
  for (const id of ["abc", "0", "-1", "1.5", "99999999999999999999"]) {
    assert.equal((await status(`/accommodations/${id}`)).status, 400, `accommodations/${id}`);
  }
  assert.equal((await status("/accommodations/99999999")).status, 404);

  // Unknown API routes return JSON 404.
  assert.equal((await status("/no-such-route")).status, 404);

  console.log("Hardening integration test passed");
}

run().catch((error) => {
  console.error("Hardening integration test failed:", error);
  process.exit(1);
});
