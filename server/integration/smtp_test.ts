// SMTP integration test: attempts to send a test email using configured SMTP env vars
// Usage: npm run test:integration:smtp

import nodemailer from 'nodemailer';

async function run() {
  try {
    const host = process.env.SMTP_HOST;
    const port = process.env.SMTP_PORT ? Number(process.env.SMTP_PORT) : undefined;
    const user = process.env.SMTP_USER;
    const pass = process.env.SMTP_PASS;
    const from = process.env.FROM_EMAIL || (`no-reply@${host}`);
    const to = process.env.TEST_SMTP_TO || process.env.SMTP_USER || 'no-reply@example.com';

    if (!host || !port) {
      console.error('SMTP_HOST and SMTP_PORT must be set for SMTP test');
      process.exit(1);
    }

    const transporter = nodemailer.createTransport({
      host,
      port,
      secure: process.env.SMTP_SECURE === 'true',
      auth: user ? { user, pass } : undefined,
    });

    console.log('Sending test email to', to);
    const info = await transporter.sendMail({
      from,
      to,
      subject: 'Live2Share SMTP test',
      text: 'This is a test email from CI/staging for Live2Share SMTP verification.',
    });

    console.log('SMTP test sent:', info.messageId || info);
  } catch (err) {
    console.error('SMTP test failed:', err);
    process.exit(1);
  }
}

run();
