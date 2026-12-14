// Integration test: submit a review for an accommodation and verify it's listed
// Run with: npm run test:integration:reviews

export {};

async function run() {
  try {
    const baseAuth = 'http://localhost:5000/api/auth';
    const baseAcc = 'http://localhost:5000/api/accommodations';

    const unique = Date.now();
    const email = `ci_rev_${unique}@example.com`;
    const username = `ci_rev_user_${unique}`;
    const password = 'ReviewPass123!';

    console.log('Registering user for reviews test');
    let res = await fetch(`${baseAuth}/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username, email, password, firstName: 'CI', lastName: 'Reviewer', userType: 'tenant' }),
    });
    if (res.status !== 201) { console.error('Register failed', res.status, await res.text()); process.exit(1); }
    const loginRes = await fetch(`${baseAuth}/login`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ identifier: email, password })
    });
    if (loginRes.status !== 200) { console.error('Login failed', loginRes.status); process.exit(1); }
    const loginBody = await loginRes.json();
    const token = loginBody.token;

    res = await fetch(`${baseAcc}`);
    const accommodations = await res.json();
    const accId = accommodations[0].id;

    console.log('Submitting review for accommodation', accId);
    const reviewRes = await fetch(`http://localhost:5000/api/reviews/accommodations/${accId}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${token}` }, body: JSON.stringify({ rating: 4, comment: 'Nice place for students' })
    });
    if (reviewRes.status !== 201 && reviewRes.status !== 200) { console.error('Review submit failed', reviewRes.status, await reviewRes.text()); process.exit(1); }

    console.log('Fetching reviews to verify');
    const getRes = await fetch(`http://localhost:5000/api/reviews/accommodations/${accId}`);
    if (getRes.status !== 200) { console.error('Failed to fetch reviews', getRes.status); process.exit(1); }
    const { reviews } = await getRes.json();
    if (!Array.isArray(reviews) || reviews.length === 0) { console.error('No reviews found after submit'); process.exit(1); }

    console.log('Reviews integration test passed');
  } catch (err) {
    console.error('Reviews integration test error:', err);
    process.exit(1);
  }
}

run();
