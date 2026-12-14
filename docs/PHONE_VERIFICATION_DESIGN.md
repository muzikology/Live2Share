# Phone number handling and deferred phone verification

**Decision (SMS option A):** SMS/OTP is deferred. No SMS provider (Clickatell, BulkSMS, Twilio) is installed
or configured. This document records what exists today and the design a future implementation must follow.
Revisit Clickatell vs BulkSMS when the first public pilot is planned.

## What exists today

- Registration needs only email and password. A phone number is **optional** and can be added, changed or removed on the profile.
- Numbers are validated and stored in E.164 (`server/phone.ts`): South African formats (`082 123 4567`, `27821234567`, `+27 82 123 4567`) and other international numbers written with `+`. The Flutter signup form uses the same rules (`lib/core/utils/phone_validator.dart`).
- The number is **private**: the public profile is an allow-list (`server/publicProfile.ts`) and contains no phone fields. The owner sees their own number and verification flag only. Tested in `server/integration/phone_test.ts`.
- `users.is_phone_verified` is separate from `users.is_email_verified`. Clients cannot set it. Changing or clearing the number resets it to `false`.
- Email verification is the only verification in use. It confirms control of a mailbox. **Neither email nor phone verification is proof of identity**, and the UI must not present it as such. (`users.is_verified` is a separate admin-controlled flag; see the audit.)
- `server/smsProvider.ts` defines the `SmsProvider` interface. `SMS_PROVIDER` may only be `none` (the default); any other value fails at the call site because no adapter exists.

## Design for future phone verification (not implemented)

Add only when SMS is approved. A provider adapter implements `SmsProvider`; the rest does not change.

**Storage.** A `phone_verifications` table: `id`, `user_id`, `phone_e164`, `code_hash` (SHA-256 with a per-row salt, never the code), `expires_at`, `attempts`, `consumed_at`, `created_at`, `request_ip`. Mirror `email_verifications`. The code is bound to the exact number it was sent to, so changing the number invalidates open codes.

**Rules.**

| Control | Proposed value |
| --- | --- |
| Code | 6 digits, from `crypto.randomInt` |
| Expiry | 10 minutes |
| Attempts per code | 5, then the code is dead |
| Resend cooldown | 60 seconds between sends |
| Sends per user | 5 per hour, 10 per day |
| Sends per phone number | 5 per day across all accounts |
| Sends per IP | 20 per day, plus the existing auth rate limiter |
| Success | sets `is_phone_verified = true`, consumes the code, deletes open codes |

**Abuse protection (SMS pumping and toll fraud).**
- Allow-list sending to countries the pilot serves (start with `+27`) and refuse premium or unknown ranges.
- Require a verified email and an authenticated session before any send; never send for anonymous requests.
- Alert on send volume per hour and set a hard monthly spending cap with the provider.
- Return a generic response for rate-limited or blocked numbers so the endpoint cannot be used to probe who owns a number.
- Log sends (user, hashed number, provider message id, status) without storing codes.

**Endpoints (proposed).** `POST /api/auth/phone/send-code` and `POST /api/auth/phone/verify`, both authenticated and rate limited. No change to registration.

**Provider choice.** Compare Clickatell and BulkSMS on: South African delivery rates, sender ID registration, delivery receipts, price per message, data-hosting location, and the operator agreement needed under POPIA. Record the choice in `docs/legal/OPERATOR_AND_THIRD_PARTY_PROCESSING_REQUIREMENTS.md`.

## Privacy notes for legal review

- A phone number is personal information. State the purpose (account security and notifications you opt into), retention, and that it is never shown publicly.
- If a provider processes numbers outside South Africa, POPIA section 72 transfer conditions apply.
- Do not use the phone number for marketing without separate consent.
