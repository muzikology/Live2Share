// Integration test: register tenant, favorite an accommodation, submit application, verify
// Run with: npm run test:integration:applications

export {};

async function run() {
  try {
    const API = `${process.env.API_URL || 'http://localhost:5000'}/api`;
    const baseAuth = `${API}/auth`;
    const baseAcc = `${API}/accommodations`;

    const unique = Date.now();
    const email = `ci_app_${unique}@example.com`;
    const username = `ci_app_user_${unique}`;
    const password = 'TenantPass123!';

    console.log('Registering tenant', email);
    let res = await fetch(`${baseAuth}/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        username,
        email,
        password,
        firstName: 'CI',
        lastName: 'Applicant',
        userType: 'tenant'
      }),
    });
    if (res.status !== 201) { console.error('Register failed', res.status, await res.text()); process.exit(1); }
    const regBody = await res.json();
    const applicantId = regBody.user?.id;

    console.log('Logging in to obtain token');
    res = await fetch(`${baseAuth}/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ identifier: email, password }),
    });
    if (res.status !== 200) { console.error('Login failed', res.status, await res.text()); process.exit(1); }
    const loginBody = await res.json();
    const token = loginBody.token;

    console.log('Fetching accommodations');
    res = await fetch(`${baseAcc}`);
    if (res.status !== 200) { console.error('Failed fetching accommodations', res.status); process.exit(1); }
    const accommodations = await res.json();
    if (!Array.isArray(accommodations) || accommodations.length === 0) { console.error('No accommodations available in seed'); process.exit(1); }
    const accId = accommodations[0].id;

    console.log('Toggling favorite for accommodation', accId);
    res = await fetch(`${baseAcc}/${accId}/favorite`, {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${token}` },
    });
    if (res.status !== 200) { console.error('Favorite toggle failed', res.status, await res.text()); process.exit(1); }

    console.log('Submitting application for accommodation', accId);
    const applicationPayload = {
      accommodationId: accId,
      applicantId,
      message: 'I am interested in this property for next semester.',
      preferredMoveInDate: new Date(Date.now() + 30*24*60*60*1000).toISOString(),
      budgetRange: '5000-10000'
    };

    res = await fetch(`${API}/applications`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${token}` },
      body: JSON.stringify(applicationPayload),
    });
    if (res.status !== 201) { console.error('Application submit failed', res.status, await res.text()); process.exit(1); }

    console.log('Fetching applications for accommodation to verify');
    res = await fetch(`${baseAcc}/${accId}/applications`, { headers: { 'Authorization': `Bearer ${token}` } });
    if (res.status !== 200) { console.error('Failed to fetch applications', res.status); process.exit(1); }
    const apps = await res.json();
    if (!Array.isArray(apps) || apps.length === 0) { console.error('No applications found after submit'); process.exit(1); }

    console.log('Applications integration test passed');
  } catch (err) {
    console.error('Applications integration test error:', err);
    process.exit(1);
  }
}

run();
