// Integration test: SQL-backed search (filters, sorting, pagination, listing type).
// Run with: npm run test:integration:search (server must be running; set API_URL for another port)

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

async function run() {
  const unique = `search_${Date.now()}`;
  const city = `Testville${Date.now()}`;
  const { token } = await call("/auth/register", "POST", 201, undefined, {
    username: unique,
    email: `${unique}@example.com`,
    password: "SearchPass123!",
    firstName: "Search",
    lastName: "Test",
    phone: "0821234567",
    userType: "landlord",
  });

  const base = {
    description: "A listing used by the search integration test.",
    address: "1 Hidden Road",
    area: "Centre",
    city,
    province: "Gauteng",
    postalCode: "2000",
    accommodationType: "house",
    totalRooms: 3,
    availableRooms: 2,
    bathrooms: 1,
  };
  const rents = [3000, 4000, 5000, 6000, 7000];
  for (let i = 0; i < rents.length; i++) {
    const rent = rents[i];
    await call("/accommodations", "POST", 201, token, {
      ...base,
      title: `Rental ${i}`,
      monthlyRent: rent,
      latitude: -26.2 + i * 0.1,
      longitude: 28.0,
      nearbyUniversities: i === 0 ? ["Wits"] : [],
    });
  }
  const sale = await call("/accommodations", "POST", 201, token, {
    ...base,
    title: "House for sale",
    listingType: "SALE",
    salePrice: 1500000,
    latitude: -26.5,
    longitude: 28.0,
  });
  assert.equal(sale.listingType, "SALE");

  // Validation: sale needs a price, rent needs a rent, unknown type is rejected.
  await call("/accommodations", "POST", 400, token, { ...base, title: "No price", listingType: "SALE" });
  await call("/accommodations", "POST", 400, token, { ...base, title: "No rent" });
  await call(`/accommodations/search?city=${city}&listingType=LEASE`, "GET", 400);

  const q = (extra: string) => call(`/accommodations/search?city=${city}${extra}`);

  const all = await q("");
  assert.equal(all.total, 6);

  const rentals = await q("&listingType=RENT");
  assert.equal(rentals.total, 5);
  const sales = await q("&listingType=sale");
  assert.equal(sales.total, 1);
  assert.equal(sales.results[0].title, "House for sale");

  // Rent range applies to rentals; sale prices are not matched by rent filters.
  const ranged = await q("&listingType=RENT&minRent=4000&maxRent=6000&sortBy=price_asc");
  assert.deepEqual(ranged.results.map((r: any) => Number(r.monthlyRent)), [4000, 5000, 6000]);
  assert.equal((await q("&listingType=SALE&maxRent=2000000")).total, 1);

  // Sorting and pagination are stable and total reflects the full match count.
  const page1 = await q("&listingType=RENT&sortBy=price_desc&limit=2&offset=0");
  const page2 = await q("&listingType=RENT&sortBy=price_desc&limit=2&offset=2");
  const page3 = await q("&listingType=RENT&sortBy=price_desc&limit=2&offset=4");
  assert.equal(page1.total, 5);
  assert.deepEqual(page1.results.map((r: any) => Number(r.monthlyRent)), [7000, 6000]);
  assert.deepEqual(page2.results.map((r: any) => Number(r.monthlyRent)), [5000, 4000]);
  assert.deepEqual(page3.results.map((r: any) => Number(r.monthlyRent)), [3000]);
  assert.equal((await q("&limit=1000")).limit, 100);

  // Distance filter and ordering happen in SQL.
  const near = await q("&listingType=RENT&latitude=-26.2&longitude=28.0&radius=25&sortBy=distance");
  assert.deepEqual(near.results.map((r: any) => r.title), ["Rental 0", "Rental 1", "Rental 2"]);
  assert.equal(near.total, 3);
  assert.equal(near.results[0].distance, 0);

  // University filter.
  const wits = await q("&university=Wits");
  assert.equal(wits.total, 1);
  assert.equal(wits.results[0].title, "Rental 0");

  // The bare-array endpoint keeps its shape.
  const bare = await call(`/accommodations?city=${city}`);
  assert.ok(Array.isArray(bare));
  assert.equal(bare.length, 6);

  // Public results never expose the exact address.
  for (const r of all.results) assert.notEqual(r.address, "1 Hidden Road");

  console.log("Search integration test passed");
}

run().catch((error) => {
  console.error("Search integration test failed:", error);
  process.exit(1);
});
