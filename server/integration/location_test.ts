// Integration test: coordinates, map viewport search, privacy rounding and the geocoding interface.
// Run with: npm run test:integration:location (server must be running with GEOCODER_PROVIDER unset)

import assert from "node:assert/strict";
import { createGeocoder, NominatimCompatibleProvider } from "../geocoding";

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

async function testProvider() {
  const requests: URL[] = [];
  const provider = new NominatimCompatibleProvider({
    baseUrl: "https://geo.example.com/", apiKey: "secret", apiKeyParam: "key", countryCodes: "za", userAgent: "test",
    fetchImpl: (async (url: URL) => {
      requests.push(new URL(url));
      return new Response(JSON.stringify([
        { lat: "-26.1767", lon: "28.0063", display_name: "Melville, Johannesburg",
          address: { suburb: "Melville", city: "Johannesburg", state: "Gauteng" } },
        { lat: "bad", lon: "1", display_name: "Broken" },
      ]));
    }) as unknown as typeof fetch,
  });
  const results = await provider.geocode("Melville");
  assert.equal(results.length, 1, "rows without valid coordinates are dropped");
  assert.deepEqual(results[0], {
    label: "Melville, Johannesburg", latitude: -26.1767, longitude: 28.0063,
    suburb: "Melville", city: "Johannesburg", province: "Gauteng",
  });
  assert.equal(requests[0].pathname, "/search");
  assert.equal(requests[0].searchParams.get("key"), "secret");
  assert.equal(requests[0].searchParams.get("countrycodes"), "za");

  const failing = new NominatimCompatibleProvider({
    baseUrl: "https://geo.example.com", apiKeyParam: "key", countryCodes: "za", userAgent: "test",
    fetchImpl: (async () => new Response("nope", { status: 500 })) as unknown as typeof fetch,
  });
  await assert.rejects(() => failing.geocode("x"), /500/);

  assert.equal(createGeocoder({} as NodeJS.ProcessEnv), null);
  assert.throws(() => createGeocoder({ GEOCODER_PROVIDER: "nominatim" } as NodeJS.ProcessEnv), /GEOCODER_BASE_URL/);
  assert.throws(() => createGeocoder({ GEOCODER_PROVIDER: "google" } as NodeJS.ProcessEnv), /Unknown GEOCODER_PROVIDER/);
}

async function run() {
  await testProvider();

  const unique = `loc_${Date.now()}_${Math.floor(Math.random() * 1e6)}`;
  const landlord = await call("/auth/register", "POST", 201, undefined, {
    username: unique, email: `${unique}@example.com`, password: "LocationPass123!",
    firstName: "Loc", lastName: "Owner", phone: "0821234567", userType: "landlord",
  });
  const suburb = `Locsuburb${Math.floor(Math.random() * 1e6)}`;
  const listing = (extra: Record<string, unknown>) => ({
    title: "Mapped place", description: "A place that appears on the map.", address: "12 Secret Street",
    area: suburb, city: "Johannesburg", province: "Gauteng", postalCode: "2109", monthlyRent: 3000,
    accommodationType: "house", totalRooms: 1, availableRooms: 1, bathrooms: 1, ...extra,
  });

  await call("/accommodations", "POST", 400, landlord.token, listing({ latitude: 95, longitude: 28 }));
  await call("/accommodations", "POST", 400, landlord.token, listing({ latitude: -26, longitude: 200 }));
  const located = await call("/accommodations", "POST", 201, landlord.token, listing({ latitude: -26.17674, longitude: 28.00631 }));
  const unlocated = await call("/accommodations", "POST", 201, landlord.token, listing({ title: "No coordinates yet" }));
  assert.equal(unlocated.latitude, null, "no geocoder configured: coordinates stay empty");

  // Viewport search only returns listings with coordinates inside the box.
  const inBox = await call(`/accommodations/search?area=${suburb}&bbox=-26.3,27.9,-26.0,28.1`);
  assert.deepEqual(inBox.results.map((r: any) => r.id), [located.id]);
  const outside = await call(`/accommodations/search?area=${suburb}&bbox=-30,20,-29,21`);
  assert.equal(outside.total, 0);
  const all = await call(`/accommodations/search?area=${suburb}`);
  assert.equal(all.total, 2, "listings without coordinates stay searchable without a viewport");

  // Suburb matching ignores case, and malformed viewports are rejected.
  assert.equal((await call(`/accommodations/search?area=${suburb.toUpperCase()}&city=JOHANNESBURG`)).total, 2);
  for (const bad of ["1,2,3", "a,b,c,d", "10,0,5,1", "-91,0,0,1"]) {
    await call(`/accommodations/search?bbox=${bad}`, "GET", 400);
  }

  // Public responses never reveal the precise point or street address.
  const publicView = (await call(`/accommodations/search?area=${suburb}&bbox=-26.3,27.9,-26.0,28.1`)).results[0];
  assert.equal(publicView.latitude, "-26.18");
  assert.equal(publicView.longitude, "28.01");
  assert.ok(!JSON.stringify(publicView).includes("Secret Street"));
  assert.equal((await call(`/accommodations/${located.id}`, "GET", 200, landlord.token)).latitude, "-26.1767400");

  // Radius search works from the rounded point and cannot narrow in on the exact coordinates.
  const near = await call(`/accommodations/search?area=${suburb}&latitude=-26.18&longitude=28.01&radius=1`);
  assert.deepEqual(near.results.map((r: any) => r.id), [located.id]);
  assert.equal(near.results[0].distance, 0);

  // Geocoding is off by default and requires a signed-in user.
  assert.equal((await call("/geo/status")).geocoding, false);
  await call("/geo/geocode?q=Melville", "GET", 401);
  await call("/geo/geocode?q=ab", "GET", 400, landlord.token);
  await call("/geo/geocode?q=Melville", "GET", 503, landlord.token);

  console.log("Location integration test passed");
}

run().catch(error => {
  console.error(error);
  process.exit(1);
});
