// Integration test: landlords can edit their own listing's allowed fields, but not ownership/moderation fields.
// Run with: npm run test:integration:listing-update

export {};

const BASE = process.env.API_URL || 'http://localhost:5000';

function fail(message: string, detail?: unknown): never {
  console.error(`FAIL: ${message}`, detail ?? '');
  process.exit(1);
}

function expect(condition: unknown, message: string, detail?: unknown) {
  if (!condition) fail(message, detail);
  console.log(`ok - ${message}`);
}

async function register(userType: 'landlord' | 'tenant', tag: string, unique: number) {
  const res = await fetch(`${BASE}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: `ci_upd_${tag}_${unique}`,
      email: `ci_upd_${tag}_${unique}@example.com`,
      password: 'UpdatePass123!',
      firstName: 'CI',
      lastName: tag,
      userType,
    }),
  });
  if (res.status !== 201) fail(`register ${tag} failed`, `${res.status} ${await res.text()}`);
  const body: any = await res.json();
  return { token: body.token as string, id: body.user.id as number };
}

const json = (token: string) => ({ 'Content-Type': 'application/json', Authorization: `Bearer ${token}` });

async function run() {
  const unique = Date.now();
  const owner = await register('landlord', 'owner', unique);
  const other = await register('landlord', 'other', unique);

  const createRes = await fetch(`${BASE}/api/accommodations`, {
    method: 'POST',
    headers: json(owner.token),
    body: JSON.stringify({
      title: 'CI update listing',
      description: 'Temporary listing created by the update test.',
      address: '1 Test Street',
      area: 'Test Area',
      city: 'Johannesburg',
      province: 'Gauteng',
      postalCode: '2000',
      monthlyRent: 5000,
      accommodationType: 'apartment',
      totalRooms: 2,
      availableRooms: 1,
      bathrooms: 1,
    }),
  });
  if (createRes.status !== 201) fail('create listing failed', `${createRes.status} ${await createRes.text()}`);
  const listing: any = await createRes.json();
  const url = `${BASE}/api/accommodations/${listing.id}`;

  try {
    // Allowed fields change, and decimals/dates are converted
    let res = await fetch(url, {
      method: 'PUT',
      headers: json(owner.token),
      body: JSON.stringify({ title: 'CI update listing (edited)', monthlyRent: 5500, availableFrom: '2027-01-01T00:00:00.000Z' }),
    });
    let body: any = await res.json();
    expect(res.status === 200, 'owner can update allowed fields (200)', body);
    expect(body.title === 'CI update listing (edited)', 'title updated', body.title);
    expect(Number(body.monthlyRent) === 5500, 'monthlyRent updated', body.monthlyRent);
    expect(String(body.availableFrom).startsWith('2027-01-01'), 'availableFrom updated', body.availableFrom);

    // Protected fields in the body are ignored, not applied
    res = await fetch(url, {
      method: 'PUT',
      headers: json(owner.token),
      body: JSON.stringify({ title: 'Still mine', landlordId: other.id, isActive: false, status: 'HIJACKED', listingStatus: 'HIJACKED', viewCount: 999999 }),
    });
    body = await res.json();
    expect(res.status === 200, 'update with extra protected fields succeeds (200)', body);
    expect(body.landlordId === owner.id, 'landlordId unchanged', body.landlordId);
    expect(body.isActive === true, 'isActive unchanged', body.isActive);
    expect(body.status !== 'HIJACKED' && body.listingStatus !== 'HIJACKED', 'status fields unchanged', [body.status, body.listingStatus]);
    expect(body.viewCount !== 999999, 'viewCount unchanged', body.viewCount);

    // Validation
    res = await fetch(url, { method: 'PUT', headers: json(owner.token), body: JSON.stringify({ totalRooms: -3 }) });
    expect(res.status === 400, 'invalid value is rejected (400)', res.status);

    // Access control
    res = await fetch(url, { method: 'PUT', headers: json(other.token), body: JSON.stringify({ title: 'Not yours' }) });
    expect(res.status === 403, 'another landlord cannot update (403)', res.status);

    res = await fetch(url, { method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ title: 'Anon' }) });
    expect(res.status === 401, 'unauthenticated update is rejected (401)', res.status);

    console.log('Listing update integration test passed');
  } finally {
    await fetch(url, { method: 'DELETE', headers: json(owner.token) }).catch(() => undefined);
  }
}

run().catch((err) => fail('unexpected error', err));
