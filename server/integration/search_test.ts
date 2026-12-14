// Simple integration test for /api/accommodations/search
// Run with: npm run test:integration:search

export {};

async function run() {
  try {
    const url = `${process.env.API_URL || 'http://localhost:5000'}/api/accommodations/search?city=Johannesburg&minRent=0&maxRent=999999`;
    console.log('Requesting', url);
    const res = await fetch(url);
    const body = await res.text();
    console.log('Status:', res.status);
    console.log('Body:', body.slice(0, 200));
  } catch (err) {
    console.error('Integration test error:', err);
    process.exit(1);
  }
}

run();
