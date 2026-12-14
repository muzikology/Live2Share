import axios from 'axios';

let cachedToken: { token: string; expiresAt: number } | null = null;

async function getAccessToken(): Promise<string> {
  const clientId = process.env.MS_CLIENT_ID;
  const clientSecret = process.env.MS_CLIENT_SECRET;
  const tenantId = process.env.MS_TENANT_ID;

  if (!clientId || !clientSecret || !tenantId) throw new Error('Missing Microsoft client credentials');

  if (cachedToken && Date.now() < cachedToken.expiresAt - 60000) {
    return cachedToken.token;
  }

  const tokenUrl = `https://login.microsoftonline.com/${tenantId}/oauth2/v2.0/token`;
  const params = new URLSearchParams();
  params.append('client_id', clientId);
  params.append('client_secret', clientSecret);
  params.append('scope', 'https://graph.microsoft.com/.default');
  params.append('grant_type', 'client_credentials');

  const resp = await axios.post(tokenUrl, params.toString(), {
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
  });

  const token = resp.data.access_token as string;
  const expiresIn = resp.data.expires_in as number;
  cachedToken = { token, expiresAt: Date.now() + expiresIn * 1000 };
  return token;
}

export async function sendMailGraph(to: string, subject: string, textBody: string) {
  const sender = process.env.MS_SENDER_EMAIL;
  if (!sender) throw new Error('MS_SENDER_EMAIL is not configured');

  const token = await getAccessToken();

  const url = `https://graph.microsoft.com/v1.0/users/${encodeURIComponent(sender)}/sendMail`;
  const payload = {
    message: {
      subject,
      body: { contentType: 'Text', content: textBody },
      toRecipients: [{ emailAddress: { address: to } }],
    },
    saveToSentItems: 'true',
  };

  await axios.post(url, payload, {
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
  });
}
