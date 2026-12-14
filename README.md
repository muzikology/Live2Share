# Live2Share - Property and Roommate Marketplace

A South African property and shared-living marketplace for finding a place, a room, or compatible people to share with. The initial launch remains focused on Johannesburg students and young professionals.

## Features

- **Property Search**: Filter rooms, shared homes, and entire properties by location and budget
- **Roommate Matching**: Compare transparent lifestyle compatibility scores
- **Rent Split Calculator**: Calculate shared costs and individual payments
- **Application System**: Students can apply with move-in dates and budget preferences
- **Landlord Tools**: Publish listings and review matching tenants
- **Trust Foundations**: Verification indicators, private messaging, and limited public profile data

## Technology Stack

- **Framework**: Flutter 3.10+
- **State Management**: Riverpod
- **Navigation**: GoRouter
- **HTTP Client**: Dio
- **UI**: Material Design 3
- **Backend**: Express.js + TypeScript
- **Database**: PostgreSQL via Drizzle ORM (Neon-compatible)

## Project Structure

```
lib/
├── core/
│   ├── models/          # Data models (Accommodation, StudentUser, Application)
│   ├── services/        # API service layer
│   └── theme/           # App theming
├── features/
│   ├── home/            # Home page
│   ├── accommodations/  # Accommodation listing, details, search
│   └── applications/    # Application management
└── main.dart           # App entry point
```

## Getting Started

### Prerequisites

- Flutter SDK 3.10 or higher
- Dart SDK 3.0 or higher
- Android Studio or VS Code with Flutter extension

### Installation

1. Clone the repository
2. Install dependencies:
   ```bash
   flutter pub get
   ```

3. Ensure the backend API is running on `http://localhost:5000`

4. Run the app:
   ```bash
   flutter run
   ```

## API Integration

The app connects to the existing Express.js backend API:

- `GET /api/accommodations` - List accommodations with filters
- `GET /api/accommodations/:id` - Get accommodation details
- `GET /api/accommodations/:id/roommates` - Get current roommates

### Email / SMTP configuration

- To enable password reset emails configure the following environment variables (see `.env.example`): `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `FROM_EMAIL` and `FRONTEND_URL`.
- When SMTP is configured the server will send real reset emails; otherwise a reset token is returned in the API response for development.

## Target Users
- Students and young professionals looking for rentals or shared homes
- People looking for compatible roommates before or after finding a property
- Property owners and landlords advertising rooms or properties

## Platform Support

- Android (Primary target)
- iOS (Cross-platform ready)
- Web (Flutter web support available)

## Contributing

This is a specialized platform for South African students. When contributing:

1. Maintain focus on student accommodation use cases
2. Include South African universities, provinces, and local context
3. Prioritize mobile-first responsive design
4. Follow Flutter best practices and Material Design guidelines