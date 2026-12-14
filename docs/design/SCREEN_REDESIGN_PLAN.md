# Live2Share screen redesign plan

Implement in order without replacing GoRouter, Riverpod, Dio or backend contracts. Each checkpoint requires analysis, relevant tests, and a loading/empty/error and navigation pass.

| Phase | Deliverable and acceptance check |
| --- | --- |
| 1. Foundation | Apply the central palette, type hierarchy, spacing and reusable layouts/states. Verify light/dark contrast and desktop width. |
| 2. Authentication | Give login, registration and recovery a coherent brand and a focused form; preserve reset links and verification. Group optional registration information without making it mandatory. |
| 3. Home and Explore | Make Explore lead to Home for signed-in users; search by location, preserve public browse links, and show three clear journeys with real inventory. Keep matching prominent. |
| 4. Listings and detail | Rework active listing cards, real photos/fallbacks, details, enquiry/application actions, and landlord-only creation controls/deep links. Preserve maps, saved actions and existing filters. |
| 5. Rooms | Distinguish room rent from property rent. Use individually returned room data, and label missing information honestly. |
| 6. Matching | Present profiles and real compatibility evidence with optional explanation, request/block actions and a clear safety disclaimer. |
| 7. Messaging | Improve inbox, conversation, refresh paths and empty/error states. Do not promise push, WhatsApp, attachments or live delivery without implementing them. |
| 8. Profile | Group account, verification, preferences, and privacy actions around existing contracts. |
| 9. Management | Present real listing, room, application and enquiry stats; keep management for permitted roles. Do not synthesize viewing/performance data. |
| 10. Polish | Verify at small/mobile and desktop widths, keyboard and screen-reader semantics, text scaling, both themes, and native builds where tools permit. |

## Implementation and pilot checklist

- Implemented: branded authentication and discovery, public search, sort and filter sheets, property photo galleries and saved listings, room prices from room records, matching with real scores and explanations, inbox refresh, email settings, and a role-gated landlord workspace. No backend changes were required.
- Browser smoke check: login and Home at mobile width, Home at desktop width, and dark-mode Rooms. The local database contains development records and at least one unrelated image uploaded to a test listing. The UI does not supply stock inventory; replace development data with approved real listings and photos before a pilot.
- Still open: real-device and signed-in role-by-role visual QA; a cross-listing room feed and any room attributes absent from the API; currently unexposed roommate housing details; recently viewed listings; inactive-property management and viewing requests; live chat, mobile push, SMS and WhatsApp. Review the remaining secondary forms and moderation flows on a device before launch.
