// Simple integration test for auth flows: register -> login -> forgot -> reset -> login
// Run with: npm run test:integration:auth

export {};

async function run() {
  try {
    const base = `${process.env.API_URL || 'http://localhost:5000'}/api/auth`;

    const unique = Date.now();
    const email = `ci_test_${unique}@example.com`;
    const username = `ci_user_${unique}`;
    const password = 'InitialPass123!';
    const newPassword = 'NewPass123!';

    console.log('Registering user', email);
    let res = await fetch(`${base}/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        username,
        email,
        password,
        firstName: 'CI',
        lastName: 'User',
        userType: 'tenant'
      }),
    });

    if (res.status !== 201) {
      console.error('Register failed:', res.status, await res.text());
      process.exit(1);
    }

    console.log('Logging in with initial password');
    res = await fetch(`${base}/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ identifier: email, password }),
    });
    if (res.status !== 200) {
      console.error('Login failed after register:', res.status, await res.text());
      process.exit(1);
    }

    console.log('Requesting password reset');
    res = await fetch(`${base}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email }),
    });

    const body = await res.json();
    console.log('Forgot-password response status', res.status);

    // Server may return a token in development fallback. Use it if present.
    const token = body?.token;
    if (!token) {
      console.error('No token returned from forgot-password; ensure SMTP is disabled in CI or provide a test SMTP. Response:', JSON.stringify(body).slice(0,300));
      process.exit(1);
    }

    console.log('Resetting password using token');
    res = await fetch(`${base}/reset-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ token, newPassword }),
    });
    if (res.status !== 200) {
      console.error('Reset password failed:', res.status, await res.text());
      process.exit(1);
    }

    console.log('Logging in with new password');
    res = await fetch(`${base}/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ identifier: email, password: newPassword }),
    });
    if (res.status !== 200) {
      console.error('Login with new password failed:', res.status, await res.text());
      process.exit(1);
    }

    console.log('Auth integration test passed');
  } catch (err) {
    console.error('Auth integration test error:', err);
    process.exit(1);
  }
}

run();
