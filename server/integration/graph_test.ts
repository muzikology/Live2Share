// Graph integration test: attempts to send a test email using Microsoft Graph app-only credentials
// Usage: npm run test:integration:graph
import { sendMailGraph } from '../microsoftMailer';

async function main() {
  const clientId = process.env.MS_CLIENT_ID;
  const clientSecret = process.env.MS_CLIENT_SECRET;
  const tenantId = process.env.MS_TENANT_ID;
  const sender = process.env.MS_SENDER_EMAIL;
  const to = process.env.TEST_SMTP_TO || process.env.MS_TEST_TO || process.env.SMTP_USER;

  if (!clientId || !clientSecret || !tenantId || !sender) {
    console.error('MS_CLIENT_ID, MS_CLIENT_SECRET, MS_TENANT_ID, and MS_SENDER_EMAIL must be set for Graph test');
    process.exit(1);
  }

  if (!to) {
    console.error('No recipient configured. Set TEST_SMTP_TO or MS_TEST_TO or SMTP_USER');
    process.exit(1);
  }

  try {
    console.log('Sending Microsoft Graph test email to', to);
    await sendMailGraph(to, 'Live2Share Graph SMTP test', 'This is a test email sent via Microsoft Graph from CI/staging.');
    console.log('Graph test sent successfully');
    process.exit(0);
  } catch (err) {
    console.error('Graph test failed:', err);
    process.exit(2);
  }
}

main();
