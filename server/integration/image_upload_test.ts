// Integration test: landlord uploads a listing image; verifies storage, access control and validation.
// Run with: npm run test:integration:image

import fs from 'fs';
import path from 'path';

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

async function register(userType: 'landlord' | 'tenant', unique: number) {
  const email = `ci_img_${userType}_${unique}@example.com`;
  const res = await fetch(`${BASE}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: `ci_img_${userType}_${unique}`,
      email,
      password: 'ImagePass123!',
      firstName: 'CI',
      lastName: userType,
      userType,
    }),
  });
  if (res.status !== 201) fail(`register ${userType} failed`, `${res.status} ${await res.text()}`);
  const body = await res.json();
  return body.token as string;
}

function imageForm(bytes: number[], filename: string, type: string) {
  const form = new FormData();
  form.append('image', new Blob([new Uint8Array(bytes)], { type }), filename);
  return form;
}

// Minimal JPEG signature + padding; the server only checks the magic bytes.
const JPEG_BYTES = [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0xff, 0xd9];

async function run() {
  const unique = Date.now();
  const landlordToken = await register('landlord', unique);
  const tenantToken = await register('tenant', unique);

  const createRes = await fetch(`${BASE}/api/accommodations`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${landlordToken}` },
    body: JSON.stringify({
      title: 'CI image upload listing',
      description: 'Temporary listing created by the image upload test.',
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
  const accId = (await createRes.json()).id as number;
  const uploadUrl = `${BASE}/api/accommodations/${accId}/images`;

  let storedFile: string | undefined;
  try {
    // Happy path
    let res = await fetch(uploadUrl, {
      method: 'POST',
      headers: { Authorization: `Bearer ${landlordToken}` },
      body: imageForm(JPEG_BYTES, 'photo.jpg', 'image/jpeg'),
    });
    const uploaded = await res.json();
    expect(res.status === 201, 'landlord can upload a JPEG (201)', uploaded);
    expect(typeof uploaded.url === 'string' && uploaded.url.includes('/uploads/'), 'response contains an /uploads/ url', uploaded);
    storedFile = path.basename(new URL(uploaded.url).pathname);

    // The file is actually served and matches what was sent
    res = await fetch(`${BASE}/uploads/${storedFile}`);
    const served = new Uint8Array(await res.arrayBuffer());
    expect(res.status === 200, 'uploaded file is served (200)');
    expect(res.headers.get('content-type')?.startsWith('image/jpeg'), 'served as image/jpeg', res.headers.get('content-type'));
    expect(Buffer.from(served).equals(Buffer.from(JPEG_BYTES)), 'served bytes match the upload');

    // The listing references the stored image
    res = await fetch(`${BASE}/api/accommodations/${accId}`);
    const listing = await res.json();
    expect(Array.isArray(listing.images) && listing.images.includes(uploaded.url), 'listing images include the uploaded url', listing.images);

    // Validation: content is checked, not the filename or declared type
    res = await fetch(uploadUrl, {
      method: 'POST',
      headers: { Authorization: `Bearer ${landlordToken}` },
      body: imageForm(Array.from(Buffer.from('<script>alert(1)</script>')), 'evil.jpg', 'image/jpeg'),
    });
    expect(res.status === 400, 'non-image content disguised as .jpg is rejected (400)', res.status);

    res = await fetch(uploadUrl, {
      method: 'POST',
      headers: { Authorization: `Bearer ${landlordToken}` },
      body: new FormData(),
    });
    expect(res.status === 400, 'missing file is rejected (400)', res.status);

    // Access control
    res = await fetch(uploadUrl, {
      method: 'POST',
      headers: { Authorization: `Bearer ${tenantToken}` },
      body: imageForm(JPEG_BYTES, 'photo.jpg', 'image/jpeg'),
    });
    expect(res.status === 403, 'tenant cannot upload (403)', res.status);

    res = await fetch(uploadUrl, { method: 'POST', body: imageForm(JPEG_BYTES, 'photo.jpg', 'image/jpeg') });
    expect(res.status === 401, 'unauthenticated upload is rejected (401)', res.status);

    // Unknown API paths are real JSON 404s
    res = await fetch(`${BASE}/api/does-not-exist`);
    expect(res.status === 404 && res.headers.get('content-type')?.includes('application/json'), 'unknown /api path returns JSON 404', res.status);

    console.log('Image upload integration test passed');
  } finally {
    await fetch(`${BASE}/api/accommodations/${accId}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${landlordToken}` },
    }).catch(() => undefined);
    if (storedFile) {
      fs.rmSync(path.join(process.env.UPLOAD_DIR || 'uploads', storedFile), { force: true });
    }
  }
}

run().catch((err) => fail('unexpected error', err));
