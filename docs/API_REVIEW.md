# API Review

Base: `/api`. Auth: `Authorization: Bearer <jwt>`. Roles in token: `tenant`, `landlord`, `agent`, `admin`, `both`, `student` (legacy).

## Endpoint inventory (as implemented)
| Area | Endpoints | Notes |
|---|---|---|
| Auth | `POST /auth/register`, `/login`, `GET /auth/me`, `POST /auth/send-verification-email`, `/verify-email`, `/forgot-password`, `/reset-password` | Register only allows `tenant`/`landlord`. Verification is not enforced elsewhere. |
| Users | `GET /users/:id`, `GET/PUT /users/me/preferences`, `PUT /users/me`, `POST /users/me/verification-documents`, `GET /users/search` | `/users/search` is unreachable (shadowed by `/:id`). |
| Accommodations | `GET /accommodations`, `/search`, `/my-listings`, `/matches`, `/:id`, `/:id/tenant-matches`, `/:id/roommates`, `/user/favorites`; `POST /`, `/:id/favorite`, `/:id/images`; `PUT/DELETE /:id` | No pagination; `/:id` and `/:id/roommates` public. |
| Applications | `POST /applications`, `GET /accommodations/:id/applications` | No status transitions. |
| Roommates | `GET /roommates/potential`, `/compatibility/:userId`, `/requests/sent`, `/requests/received`; `POST /roommates/request(s)`; `PUT /roommates/requests/:id[/:action]`; `DELETE /roommates/requests/:id` | Not paginated; no block handling. |
| Messages | `GET /messages/conversations`, `/conversation/:userId`; `POST /messages`; `PUT /:id/read`; `DELETE /:id` + Socket.io | No relationship checks. |
| Reviews | accommodation and user reviews CRUD | Reviews are not gated on a verified stay. |
| Admin | `GET /admin/password-resets`, `POST /admin/password-resets/:id/revoke` | Nothing for moderation. |
| Misc | `GET /search/suggestions`, `GET /uploads/*` | Suggestions loads all active listings per keystroke. |

## Cross-cutting issues
1. **Validation**: Zod on most writes; but `parseInt(req.params.id)` is used unchecked in many handlers (NaN reaches SQL). Add a shared `idParam` validator.
2. **Error handling**: handlers each catch and log with `console.error`; global handler rethrows. Introduce an `AppError` class, one error middleware, no rethrow, generic 500 body.
3. **Status codes**: invalid/expired token returns 403; should be 401 so clients can refresh/logout.
4. **Response shape**: search returns `{total, results}` on `/search` but a bare array on `/`; some responses camelCased via a recursive helper, others raw Drizzle. Define DTOs per resource.
5. **Pagination**: none. Standard `?limit=&cursor=` (or `page`) with a max limit of 50 and a `{items, nextCursor}` envelope for new endpoints; keep the legacy array response behind the existing path for client compatibility until Flutter is updated.
6. **Authorisation**: ownership checks exist for listing update/delete/images. Missing: published-state checks for reads, applicant/landlord checks for status changes, conversation permission checks, role vs ownership for agents.
7. **Observability**: no request ID, no structured logs, no `/health`.
8. **Rate limiting**: global 100/15 min per IP and 5/15 min on login/register in production; keyed by IP only. Consider IP+identifier for login.

## Proposed contract additions (in order)
1. `GET /health` (DB ping).
2. `PATCH /applications/:id/status` (landlord: `UNDER_REVIEW|VIEWING_REQUESTED|ACCEPTED|REJECTED`; applicant: `WITHDRAWN`), with `application_events` audit.
3. `POST /users/:id/block`, `DELETE /users/:id/block`, `POST /reports` (listing/user/message).
4. `GET /accommodations` pagination, `listingType`, `bedrooms`, `bathrooms`, `moveInBefore`, `sort`.
5. `rooms` CRUD under `/accommodations/:id/rooms`.
6. `GET /admin/reports`, `POST /admin/listings/:id/suspend`.
