# Implementation Roadmap

Status values: Not started, In progress, Implemented, Tested, Blocked. "Tested" means automated tests ran green against a real database or the Flutter test runner. Nothing is "production-ready" until the pilot checklist is signed off.

## Recommended order, complexity and dependencies
| Order | Phase | Complexity | Depends on | Status |
|---|---|---|---|---|
| 1 | Audit docs (Phase 1) | S | - | Implemented |
| 2 | 1a Privacy/security hotfixes (C1-C3, H3) | S | - | Tested |
| 3 | 1b Application lifecycle + audit trail (H1) | M | 1a | Tested (backend + Flutter: applicant list/cancel, landlord approve/reject; widget tests use a stubbed API, not exercised on a device) |
| 4 | 1c CI repair, migrations standard (H7) | S | - | Tested (CI green on GitHub: backend, Flutter, email-provider jobs; Flutter SDK pinned to 3.35.2) |
| 5 | 1d Error middleware, `/health`, id validation (M4, M9) | S | - | Tested |
| 6 | Flutter foundation: `AppConfig` (dart-define base URL, https required in release; `config/*.json` per environment via `--dart-define-from-file`), secure `TokenStore` (keystore + legacy migration), GoRouter auth guard, single HTTP stack (`ApiService.shared` Dio + `ListingsApi`; `http` package removed) with 401 sign-out. Not yet exercised on a device/emulator | M | - | Tested (unit/widget only) |
| 7 | Phase 2 search: pagination, SQL filters, listing type, indexes | M-L | 1c, DB decisions | Tested (backend integration + Flutter widget tests; not yet run on a device). Migration `0003`: `listing_type`, `sale_price`, search indexes. Search paginates (`limit` default 20, max 100; `offset`), filters/sorts/distance in SQL, `total` is the full match count. Sale listings use `salePrice`; rent filters apply to the price of the listing type. Dev DBs created with `db:push` have no migration history: apply new migrations with psql or recreate the DB. |
| 8 | Phase 3 rooms model | L | 7 | Tested (backend: rooms table, room CRUD, apply-to-room, approve/cancel reserve/release, integration test). Flutter room list, apply picker and landlord Rooms page are implemented but not yet exercised on a device |
| 9 | Phase 7 block/report/moderation + admin endpoints | M-L | 1b | Tested (backend integration: `user_blocks`, `reports`, `moderation_actions`, `users.is_suspended`; admin can dismiss, suspend a listing or user, and restore; suspension rejects existing tokens immediately and blocks login; every admin action is recorded). Flutter has a Report-listing action on the detail page only; no block UI, admin UI, or user-facing report status yet. Blocks do not yet restrict messaging (row 10) |
| 10 | Messaging permissions + block integration | M | 9 | Tested (backend integration: `canMessage` policy shared by REST and WebSocket sends. Allowed when replying, after an application between the two users, with a roommate request, or when contacting the owner of a live listing; blocks and suspensions always deny, without revealing the block. WebSocket sends are now validated and no longer broadcast online/offline presence to everyone; typing is not relayed across blocks. The WebSocket path itself is not covered by an automated test. Flutter chat shows the server's reason on denial; no block button in the UI yet) |
| 11 | Phase 4 matching v2 (constraints, explanations, visibility, config) | M-L | 9 | Partly done: server returns `reasons`/`concerns`/`missing`, a house-preferences factor (weights in exported `weights`), and excludes blocked/suspended users (integration tested). Flutter profile page shows the explanations and has a Block action (analyzer clean; not exercised on a device). Not done: hard dealbreaker constraints, opt-out of matching visibility. |
| 12 | Phase 8 storage abstraction + metadata + migration | M-L | Provider decision | Partly done: storage driver interface, local + S3-compatible (R2) drivers; tested against a fake S3 only, not a real bucket. No metadata table/migration of existing files yet. See docs/MAP_AND_STORAGE_CONFIG.md |
| 13 | Phase 9 location/map | M | 7 | Partly done: bbox/area/city search, privacy-rounded spatial filters, coordinate validation, geocoder interface (tested with fake fetch), Flutter map/list toggle with markers, search-this-area and fallbacks. Map UI not exercised on a device; no real geocoder or tile provider configured; no autocomplete UI |
| 14 | Phase 10 UI/nav redesign | L | 6, 7, 11 | Partly done: persistent bottom navigation (Explore / Rooms / Matches / Messages / Profile) via `ShellRoute`, with unit and widget tests; chat, details and forms stay full-screen. Visual redesign, empty/loading state polish and accessibility review not done; not exercised on a device |
| 15 | Phase 6 landlord dashboard | M-L | 3, 8 | Partly done: `GET /api/landlord/summary` (pending/approved applications, rooms by status, views; landlord-only, integration tested) and dashboard summary cards, pending badges and a Suspended chip (Flutter model test; not exercised on a device). Not done: application inbox across listings, listing analytics beyond views, occupancy history. |
| 16 | Phase 12 E2E scenarios A-D | L | all above | Not started |
| 17 | Phase 13/14 deployment docs, analytics, pilot checklist | M | hosting decision | Blocked (decision) |
| 18 | Phase 11 monetisation entitlement model (design only) | S | - | Not started |
| 20 | Optional private phone number; SMS/OTP deferred | S | SMS decision (defer) | Tested (backend integration + Dart unit test): E.164 normalisation, optional at registration, never in the public profile, `isPhoneVerified` server-controlled and reset when the number changes, `SmsProvider` seam with SMS disabled. Not done by decision: any SMS provider and the OTP flow. See docs/PHONE_VERIFICATION_DESIGN.md |
| 19 | Email (Resend + provider abstraction), notifications, consent, suppression, webhooks | M | hosting/email decisions | Partly done: provider interface (console/Resend/SMTP/Graph), HTML+text templates, idempotent sending, preferences and unsubscribe, bounce/complaint suppression, signed webhook, auth flows moved onto it, application/roommate/enquiry notifications (integration tested with fake providers only). Not done: real Resend account/domain, login-alert and viewing-request emails (no feature), marketing campaigns. See docs/EMAIL_SETUP.md |

## Phase 1a checklist (Tested: `npm run test:integration:privacy` passed against a live local Postgres; `tsc` and `flutter test` pass)
- [x] C1 Applicant response uses an allow-listed DTO (no contact data, no documents, no DOB, no student ID, no emergency contact).
- [x] C2 Public listing detail: only published/active listings (owner/admin may view their own); landlord email/phone removed; street address withheld from non-owners (suburb and approximate coordinates only).
- [x] C3 `/accommodations/:id/roommates` removes date of birth and requires published listing.
- [x] H3 `/users/search` reachable; numeric id validation on `/users/:id`.
- [x] Tests in `server/integration/privacy_test.ts` (also covers duplicate/own-listing application rules and tenant-matches contact redaction).
- Behaviour change: tenants no longer see exact addresses or coordinates until Phase 1b adds disclosure after an accepted application.
- Not yet re-run: the older integration suites (they hardcode port 5000).

## Phase 1b notes
- `PATCH /api/applications/:id/status` (`approved`/`rejected` by owner or admin from `pending`; `cancelled` by the applicant from `pending`/`approved`); other transitions return 409. Row-locked in a transaction.
- Every creation and transition is recorded in the new `application_events` table (migration `0002_application_events.sql`).
- `GET /api/applications/mine` lists the caller's applications.
- Listing detail returns the exact address and coordinates to an applicant with an `approved` application, with `addressDisclosed: true`.
- Approval does not decrement `availableRooms` (several applicants may be approved for one room); it is refused when none are available. Decide the allocation rule with the `rooms` model.
- Not built: Flutter screens for applicant status and landlord approve/reject; notifications.

## Phase 1c/1d notes
- CI is now `.github/workflows/ci.yml` (the old `integration.yml` was removed): backend job (tsc, build, `db:migrate` on an empty Postgres, seed, health-gated server start, full integration suite), optional email-provider job gated on env (not `secrets` in `if`), and a Flutter job on the stable channel (`flutter analyze --no-fatal-infos`, `flutter test`). No `|| true`.
- Removed: placeholder/unreviewed deploy jobs (staging rsync/SSH, Cloud Run with `--allow-unauthenticated`) and the stale Flutter `integration_test`, which needs a device and an out-of-date UI flow. Re-add deployment once hosting is decided.
- Migration standard: committed SQL in `migrations/` is the source of truth (`npm run db:generate`, then `npm run db:migrate`). `0000`-`0002` verified on an empty database. `db:push` is for throwaway dev DBs only.
- `GET /api/health` (DB ping, no data), unified error handler (no rethrow, malformed JSON -> 400, 500s hidden in production), invalid token -> 401, positive-integer validation on route ids, CORS closed in production unless `ALLOWED_ORIGINS` is set.
- Integration tests honour `API_URL` (server origin); the seed is idempotent.
- Known: Dockerfile still uses Node 18 (CI uses 20); the Docker image does not ship `migrations/` or run them; Flutter has 34 existing analyzer infos (deprecations/const).

## Decisions awaiting the product owner
See section 7 of `TECHNICAL_AUDIT.md`: sale listings, room model, hosting/object storage, email/SMS providers, legal review.

## Production readiness
Current assessment: **Not ready - critical blockers remain** (C1-C3 fixed and tested in 1a; no moderation, block/report, Flutter application UI, persistent storage, or deployment/backup procedure yet). Technical readiness is separate from commercial demand, which has not been validated.
