# Email setup

Live2Share sends transactional email through a provider-independent layer in `server/email/`.
Resend is the chosen production provider. SMTP and Microsoft Graph remain available, and other
providers (SES, Postmark) can be added by implementing `EmailProvider` in `providers.ts`.

**Status:** tested with a fake provider and a fake `fetch` only. No real email has been sent through
Resend, and no Resend account or domain has been configured by this project.

## Local development (nothing is sent)

With `EMAIL_PROVIDER` unset or `console`, emails are logged to the server console
(`[email:console] to=... subject=...`, plus the plain-text body outside production).
In non-production, `/auth/send-verification-email` and `/auth/forgot-password` also return the
`code` / `token` in the response so tests and the Flutter app can be driven without a mailbox.
Production never returns these.

## What is sent

| Template | Trigger | Honours "notifications off"? |
| --- | --- | --- |
| `verifyEmail` | registration / resend verification | No (account email) |
| `passwordReset` | forgot password | No (security email) |
| `passwordChanged` | after a password reset | No (security email) |
| `roommateRequest` / `roommateAccepted` | roommate request created / accepted | Yes |
| `newEnquiry` | first message to a landlord or agent | Yes |
| `applicationReceived` | tenant applies (to the listing owner) | Yes |
| `applicationStatus` | owner approves/rejects (to the applicant) | Yes |
| `marketing` | not triggered by any feature yet | Needs opt-in |
| `viewingRequestConfirmation` | template only: the app has no viewing-request feature yet | Yes |

Not implemented: a login/new-device security notification (login is not tracked per device).

Behaviour guarantees (covered by `npm run test:integration:email`):

- **Idempotency.** Each event has a key (for example `application-status:42:approved`). The same key never sends twice; a previously *failed* delivery may be retried.
- **Never breaks a request.** `sendEmail` never throws. Failures are stored in `email_deliveries` (`status = failed`) and retryable errors (network, 429, 5xx) are retried once.
- **Consent.** Users can switch off activity emails and control marketing via `GET/PUT /api/email/preferences`. Marketing is sent only with explicit opt-in (`marketing_consent_at` is recorded), includes `List-Unsubscribe` / one-click headers, and is unsubscribed via `/api/email/unsubscribe?token=...` (signed token, no login needed).
- **Suppression.** Hard bounces and spam complaints are added to `email_suppressions`; nothing further is sent to those addresses. Transient bounces are not suppressed.
- **Templates** are HTML plus plain text in the Live2Share colours, and user-supplied text is HTML-escaped.

## Production setup (Resend)

Do these only when you are ready to send real mail; they may involve cost depending on the Resend plan.

1. Create a Resend account and **add and verify a sending domain**. Use a subdomain such as `mail.<yourdomain>` so mail reputation is separate from the main domain.
2. Add the DNS records Resend shows you:
   - **SPF** (TXT) and **DKIM** (CNAME/TXT) records, exactly as given.
   - **DMARC** (TXT at `_dmarc.<domain>`). Start in monitoring mode, for example `v=DMARC1; p=none; rua=mailto:dmarc@<yourdomain>`, review the reports, then move to `p=quarantine` and later `p=reject`.
3. Create an API key with sending access only and store it in your secret manager as `RESEND_API_KEY`.
4. Set `EMAIL_PROVIDER=resend`, `EMAIL_FROM="Live2Share <no-reply@mail.<yourdomain>>"`, optionally `EMAIL_REPLY_TO` and `EMAIL_MARKETING_FROM`. The server refuses to start if `EMAIL_PROVIDER=resend` is set without the key or sender.
5. Set `PUBLIC_API_URL` (used for unsubscribe links) and `APP_BASE_URL` (links inside emails) to the real HTTPS URLs.
6. Create a webhook in Resend pointing to `https://<api-host>/api/webhooks/resend`, subscribe to `email.delivered`, `email.delivery_delayed`, `email.bounced`, `email.complained` and `email.failed`, and store the signing secret as `RESEND_WEBHOOK_SECRET`. Requests are verified with the Svix-style HMAC and a 5-minute timestamp window; replays are ignored by event id.
7. Send a test to a mailbox you own, then confirm the delivery status moves from `sent` to `delivered` in `email_deliveries`.

## Open items

- Marketing email is plumbing only. Before any promotional sending, the privacy notice and consent wording need legal review (see `docs/legal/` once drafted).
- Transactional and marketing mail share the sending domain unless `EMAIL_MARKETING_FROM` uses a different subdomain; a separate subdomain is recommended.
- No per-user send rate limit beyond the existing auth endpoint limiters.
