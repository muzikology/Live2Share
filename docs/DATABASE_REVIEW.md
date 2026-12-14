# Database Review

Source: `shared/schema.ts`, `migrations/0000`, `0001`. 12 tables: users, password_resets, email_verifications, accommodations, tenant_profiles, roommates, applications, roommate_requests, messages, reviews, user_reviews, favorites, rental_agreements.

## Integrity
| Issue | Severity | Recommendation |
|---|---|---|
| Only PK, `users.username/email` and `tenant_profiles.user_id` unique constraints exist. | High | Add unique: `favorites(user_id, accommodation_id)`; `roommate_requests` on the unordered user pair for active statuses; `applications(accommodation_id, applicant_id)` partial where status is active; `reviews(accommodation_id, reviewer_id)`. |
| All FKs `ON DELETE no action`; users cannot be deleted. | High (POPIA) | Decide per table: cascade for personal data (favorites, tokens, tenant_profiles), `SET NULL`/anonymise for messages, reviews, applications. Add `deleted_at` + anonymisation job. |
| Status/enum fields are free `text` (`user_type`, `status`, `listing_status`, `accommodation_type`). | Medium | Add `CHECK` constraints or pg enums; keep Zod enums as the source of truth. |
| Currency in `decimal` is returned as strings and compared with `parseFloat`. | Low | Acceptable; keep API contract explicit (strings) and test it. |
| `timestamp` without time zone. | Low | Move to `timestamptz` in a dedicated migration. |
| `accommodations.available_rooms` and `total_rooms` are independent integers with no check. | Medium | `CHECK (available_rooms <= total_rooms)`; derive from `rooms` when introduced. |
| `source_owner_id` has no FK and is client-influenced. | Medium | FK to users or remove from client input. |
| `users` mixes auth, public profile, private verification data and matching attributes. | Medium | Longer term split private verification data and roommate profile. Short term: never return the raw row. |
| `verification_documents` and `student_id` stored on `users` as plain text/array. | High (POPIA) | Move to a restricted `verification_documents` table with storage reference, access log and retention date. |

## Indexes
No secondary indexes exist. Recommended first set: `accommodations(city, area)`, `accommodations(listing_status, status, is_active)`, `accommodations(landlord_id)`, `applications(accommodation_id)`, `applications(applicant_id)`, `messages(sender_id, receiver_id, created_at)`, `messages(receiver_id, is_read)`, `roommate_requests(target_user_id, status)`, `tenant_profiles(preferred_city)`. Evaluate PostGIS only after Johannesburg-scale data exists; a bounding-box filter on indexed lat/long is sufficient for the pilot.

## Missing tables for the target product
`rooms`, `listing_images` (metadata, ordering, storage key), `blocks`, `reports`, `moderation_actions`, `application_events` (audit history), `viewing_requests`, `saved_searches`, `notifications`, `analytics_events`, `audit_log`, `subscriptions`/`entitlements` (design only for pilot), `roommate_profile_visibility`.

## Migration strategy
- Migrations exist (`npm run db:migrate`) but CI and the README flow use `drizzle-kit push`, which can drop data and is not reviewable. Standardise on `db:generate` + `db:migrate`; forbid `push` outside local dev.
- Remove `|| true` from CI migration steps.
- Each migration PR must include a short note in `docs/` describing impact and rollback.

## Soft deletion and expiry
Listings use `is_active=false` for delete, plus `status` and `listing_status`; the three overlap. Define one lifecycle (`DRAFT`, `PENDING_REVIEW`, `PUBLISHED`, `PAUSED`, `ARCHIVED`, `SUSPENDED`) and an `expires_at` with a scheduled job. No expiry exists today.

## Query performance
- Search reads every active row then filters in application memory (radius, university, sort). Move filters, sort, `LIMIT/OFFSET` (or keyset) into SQL.
- `/messages/conversations` loads all messages and queries each partner (N+1). Replace with `DISTINCT ON` or a conversations view.
- `/accommodations/user/favorites` is N+1.
- `/roommates/potential` loads all tenants and scores in memory; add SQL pre-filters (city, budget band) and pagination.
