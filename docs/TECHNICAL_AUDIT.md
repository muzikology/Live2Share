# Live2Share Technical Audit

Audit date: 2026-12-14. Baseline: `main` @ `960f391`. Method: code read of `server/`, `shared/`, `migrations/`, `lib/`, CI and Docker config. Nothing here was exercised against a deployed environment; "Working" means the code path exists and was read, not that it was run on a device.

Severity: **Critical** (privacy/security breach or data loss), **High** (core journey broken or unsafe), **Medium**, **Low**.

## 1. Confirmed architecture

| Layer | Confirmed |
|---|---|
| Mobile/web client | Flutter (Dart >=3.0), `flutter_riverpod`, `go_router`, `dio`; also `http`, `provider`, `sqflite` declared. 40 Dart files under `lib/`. |
| API | Node 18, Express 4, TypeScript, single process on port 5000. Helmet, CORS, `express-rate-limit`, Zod validation, JWT (7 days) + bcrypt (10 rounds). |
| Real-time | Socket.io in `server/websocket.ts` (JWT handshake). |
| Database | PostgreSQL via Drizzle (`postgres` driver). 12 tables. Two migrations; CI uses `drizzle-kit push`. |
| Files | Multer in-memory then written to `UPLOAD_DIR` on local disk; URLs stored as absolute strings in `accommodations.images[]`. |
| Email | Nodemailer SMTP with Microsoft Graph fallback; falls back to logging the code. |
| Deploy | `Dockerfile` (multi-stage, Node 18 alpine), `.github/workflows/integration.yml` (CI plus placeholder deploys), `codemagic.yaml`. |

Structure: routes are one-file-per-area (`authRoutes`, `accommodationRoutes`, ...). There is **no service or repository layer**; handlers query Drizzle directly. Shared schema lives in `shared/schema.ts`.

Not present: Redis, queue, object storage, PostGIS, push notifications, payments, analytics, admin UI. The older `IMPLEMENTATION_PLAN.md` describes several of these as if planned or done; treat it as aspirational.

## 2. Workflow classification

| # | Workflow | Status | Notes |
|---|---|---|---|
| 1 | Registration / login | Partially implemented | Works; no refresh/revocation; invalid token returns 403 not 401; tokens stored in SharedPreferences. |
| 2 | Email verification | Partially implemented | Code issue/verify exist and are rate limited. Verification is never enforced anywhere. Depends on SMTP/Graph config (external). |
| 3 | Landlord registration | Partially implemented | Anyone can self-register as `landlord` and publish immediately. No verification/authority declaration. |
| 4 | Property creation | Partially implemented | Zod-validated. Publishes instantly (`PUBLISHED`). No sale listings, no per-room model. |
| 5 | Photo upload | Implemented but unreliable | Magic-byte validation, size/count limits, owner check are good. Local disk only; no delete/replace; no metadata table; absolute URLs baked into DB. |
| 6 | Property discovery | Implemented but unreliable | Many filters but no pagination; filtering/sorting in memory; no bedrooms/bathrooms/move-in/sale filters. |
| 7 | Location search | Partially implemented | Exact, case-sensitive city/area equality; Haversine in app code; Google Places autocomplete on client only. |
| 8 | Property details | Implemented but unsafe | Leaks full address, landlord email and phone to anonymous users; serves unpublished listings; counts every request as a view. |
| 9 | Room availability | Missing | Only `availableRooms` integer; no room records. |
| 10 | Roommate profile | Partially implemented | Lifestyle fields on `users`, housing prefs in `tenant_profiles`. No visibility controls. |
| 11 | Compatibility matching | Partially implemented | Weights already match the target 25/25/20/10/10/10, hardcoded. No mandatory constraints, explanations, blocking, pagination. |
| 12 | Match requests | Partially implemented | Send/accept/decline/cancel exist. Duplicate check is one-directional and permanent; no notification; no blocked-user handling. |
| 13 | Applications | Partially implemented | Create and list only. **No status-change endpoint**, no duplicate or availability checks. |
| 14 | Messaging | Implemented but unsafe | Works; anyone can message anyone; no block/report; presence broadcast to all users. |
| 15 | Landlord applicant management | Partially implemented | Landlord can list applicants; cannot act on them via API. |
| - | Tests | Partially implemented | 9 backend integration scripts (need live DB; not unit tests) and 4 Flutter tests. CI workflow likely does not run (see 6). |

## 3. Findings (security and correctness)

### Critical
- **C1. Applicant data over-exposure** (`server/applicationRoutes.ts`): the landlord listing endpoint returns the full `users` row minus password (email, phone, date of birth, student ID, emergency contact, `verificationDocuments`). Only fields needed to review an application should be returned.
- **C2. Public listing detail leaks private contact data** (`GET /api/accommodations/:id`): returns landlord `email` and `phone` and the full street `address` to unauthenticated callers; also returns drafts, archived and inactive listings.
- **C3. Resident PII on public endpoints** (`GET /api/accommodations/:id/roommates`): returns `dateOfBirth`, `gender` and lifestyle data of current residents with no authentication.

### High
- **H1. No application state machine**: status is always `pending`; no approve/reject/withdraw endpoint; applicants can apply repeatedly, to their own listing, and to unpublished or full listings; no transaction/audit.
- **H2. Messaging has no authorisation model**: any authenticated user can message any user ID; no block/report; WebSocket `send_message` skips Zod validation and length limits; `user_online/offline` broadcast to every connected user; only one socket per user tracked.
- **H3. Route shadowing**: `GET /api/users/search` is declared after `GET /api/users/:id`, so it is unreachable (`:id` matches "search", `parseInt` gives NaN).
- **H4. No pagination anywhere**: search, matches, conversations, favourites load all rows; N+1 queries in `/conversations` and `/user/favorites`.
- **H5. Unmoderated publishing**: any self-registered landlord goes live immediately; `sourceOwnerId` is client-supplied; no report/suspend flow.
- **H6. Account deletion impossible**: every FK is `ON DELETE no action` and there is no deletion endpoint (POPIA).
- **H7. CI does not do what it claims**: `if: ${{ secrets.X }}` is not valid at job level; `db:push || true` hides schema failures; Flutter pinned to 3.13 while the app is built on 3.35; no `tsc` or unit-test step.

### Medium
- M1. 7-day JWT with role embedded; no revocation; stale role after change.
- M2. Default CORS `*` with `credentials: true` if `ALLOWED_ORIGINS` is unset.
- M3. Prod auth limiter of 5/15 min per IP will lock out users behind shared campus/residence NAT.
- M4. Global error handler responds then rethrows; 500 bodies echo `err.message`.
- M5. Roommate matching only includes `userType = 'tenant'`, but `requireTenant` allows `student`, `both`, `admin`; inconsistent.
- M6. Roommate request: a rejected request blocks re-sending forever; A to B and B to A can both exist; no unique constraint, so races create duplicates.
- M7. Uploads on container disk: lost on redeploy (Dockerfile has no volume); URL host baked into DB rows.
- M8. `viewCount` incremented on every GET (bots, repeated refresh).
- M9. Console-only logging; no request IDs; no health endpoint.
- M10. `adminRoutes` only covers password-reset records (returns token hashes); no moderation or reporting.

### Low
- Dead/duplicate code: `ApiService` (http), `DioApiService`, `AuthService` each build clients and read the token separately; two details pages and two create-listing pages.
- Generated files tracked (`.flutter-plugins-dependencies`, `GeneratedPluginRegistrant.java`); root-level scratch docs and scripts.
- Favourites toggle has no unique constraint (double-tap race).

## 4. Flutter findings
- Base URL defaults to `http://localhost:5000/api`; unusable on Android emulator (`10.0.2.2`) or devices; cleartext HTTP. Needs per-flavour `--dart-define` and HTTPS.
- Token and user id in `SharedPreferences` (plaintext). Should be `flutter_secure_storage` or equivalent.
- `main.dart`: `initialLocation: '/login'`, no auth redirect/guard; any route is reachable. Path params parsed with `int.parse` (crash on malformed deep links). App class still named `StudentShareApp`.
- No 401 handling/interceptor logout; three separate HTTP layers.
- Navigation is page-to-page; no persistent 5-destination shell (Explore / Rooms / Matches / Messages / Profile).
- Favourites TODO in `accommodation_details_page.dart`.
- Tests: 3 widget tests plus 1 integration test; no provider, navigation or form-validation coverage.

## 5. UI/UX weaknesses (from code structure; no device review yet)
- Roommate matching is a secondary route, not a primary destination.
- Home does not state the proposition or three journeys.
- No map view, saved searches, report/share, viewing request, notifications, or onboarding.
- Empty/error states exist per page but are not shared components.

## 6. What is good and must be preserved
- Zod validation on most write endpoints; field whitelisting on listing update.
- Image upload hardening (magic-byte detection, UUID names, owner check, size/count limits).
- Verification codes and reset tokens stored hashed; scoped rate limiters.
- `publicProfile` helper for roommate endpoints; weights already match target model.
- Soft-delete of listings; production guard for `JWT_SECRET` and `DATABASE_URL`.

## 7. Open questions needing a decision
1. **Sale listings**: the schema is rent-only. Adding `listingType` (rent/sale) affects search, pricing and UI. Recommended: add `listingType` plus `salePrice`, keep rent as default.
2. **Room model**: recommended new `rooms` table (FK to accommodations) with availability derived from rooms, keeping `availableRooms` as a denormalised cache updated transactionally.
3. **Hosting and object storage provider** (cost and operations): needed before storage abstraction is finalised.
4. **Email/SMS providers** for verification and notifications.
5. **Legal review** of POPIA consent text, T&Cs and privacy policy (cannot be decided by engineering).
