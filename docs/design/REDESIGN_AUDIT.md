# Live2Share redesign audit

The Flutter preview starts on login. A mobile-width browser review showed a readable but generic form with no product story or prominent discovery entry. The supplied reference establishes a more useful direction: three recognizable journeys, clear intent labels, and extra emphasis on finding people. Its photos are illustrative, not inventory.

| Area | Existing screens and shared UI | Findings |
| --- | --- | --- |
| Discovery | Home, Explore/Rooms, property recommendations, property detail, listing forms; accommodation card, map, filters, location autocomplete, application, rent calculator | Home lists links without real inventory. Explore and Rooms share one result type. Two detail and two listing-form implementations exist; confirm route and embedded use before modifying either. Browse surfaces show a creation control to tenants. |
| Matching | Matches, roommate profile, requests, tenant preferences, landlord tenant matches | Backend returns compatibility and factors. The explanation and block flow already exist; list/profile hierarchy does not distinguish matching from generic search. |
| Communication | Messages, chat, shared action feedback | REST inbox and chat; no Flutter live subscription or push. First enquiry email is conditional. Attachment control is a placeholder, not a feature. |
| Accounts | Login, registration, password reset, profile, email verification dialog, roommate preferences | Long sign-up and profile screens mix optional information with primary tasks. No standalone privacy/settings routes. Do not equate email verification with identity or safety. |
| Management | Dashboard, room manager, tenant matches, tenant and landlord applications | Summary has listing, application, message and room aggregates. Some desired viewing/performance data is not available in the dashboard contract. Keep owner/role checks independent of presentation. |
| Reviews | Review list, editor, cards, summary | Existing feature code; preserve current entry points. |

`main.dart` owns GoRouter and a five-tab shell. Explore previously targets search rather than Home. Public browse/detail and authenticated flows share the same router. Riverpod owns the API provider and some detail providers; other views use local state or `ListingsApi` over the shared Dio client. ThemeMode follows system and Inter is bundled; many widgets still override color and spacing locally.

The search API returns property records, including properties with available rooms, not a global room feed. Individual prices/photos/bathroom/furnishing are available from the existing per-property room API. Do not substitute property rent for missing individual rent or claim unknown occupancy, utilities, dates or verification. A separate featured-person, recently-viewed or cross-listing room endpoint was not identified.
