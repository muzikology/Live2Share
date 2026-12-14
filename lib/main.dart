import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/navigation/main_shell.dart';
import 'package:live2share/core/theme/app_theme.dart';
import 'package:live2share/features/accommodations/presentation/pages/accommodations_page.dart';
import 'package:live2share/features/accommodations/presentation/pages/saved_listings_page.dart';
import 'package:live2share/features/profile/presentation/pages/email_settings_page.dart';
import 'package:live2share/features/roommates/presentation/pages/roommate_profile_page.dart';
import 'package:live2share/features/accommodations/presentation/pages/add_accommodation_page.dart';
import 'package:live2share/features/accommodations/presentation/pages/property_details_page.dart';
import 'package:live2share/features/applications/presentation/pages/applications_page.dart';
import 'package:live2share/features/applications/presentation/pages/listing_applications_page.dart';
import 'package:live2share/features/landlord/presentation/pages/manage_rooms_page.dart';
import 'package:live2share/features/authentication/presentation/pages/login_page.dart';
import 'package:live2share/features/authentication/presentation/pages/signup_page.dart';
import 'package:live2share/features/authentication/presentation/pages/reset_password_page.dart';
import 'package:live2share/features/home/presentation/pages/home_page.dart';
import 'package:live2share/features/messages/presentation/pages/chat_page.dart';
import 'package:live2share/features/messages/presentation/pages/messages_page.dart';
import 'package:live2share/features/profile/presentation/pages/profile_page.dart';
import 'package:live2share/features/roommates/presentation/pages/roommate_matches_page.dart';
import 'package:live2share/features/roommates/presentation/pages/roommate_requests_page.dart';
import 'package:live2share/features/tenants/presentation/pages/tenant_preferences_page.dart';
import 'package:live2share/features/landlord/presentation/pages/landlord_dashboard_page.dart';
import 'package:live2share/features/landlord/presentation/pages/tenant_matches_page.dart';
import 'package:live2share/features/accommodations/presentation/pages/property_matches_page.dart';
import 'package:live2share/core/storage/token_store.dart';
import 'package:live2share/core/services/auth_service.dart';
import 'package:live2share/core/services/dio_api_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TokenStore.instance.load();
  runApp(const ProviderScope(child: StudentShareApp()));
}

class StudentShareApp extends StatelessWidget {
  const StudentShareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Live2Share',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}

const _authPages = {'/login', '/signup', '/reset-password'};

// Browsing listings is public; everything else needs a session.
bool _isPublicPath(String path) =>
    _authPages.contains(path) ||
    path == '/' ||
    path == '/accommodations' ||
    path.startsWith('/accommodation/');

FutureOr<String?> _authRedirect(BuildContext context, GoRouterState state) {
  final path = state.matchedLocation;
  final signedIn = TokenStore.instance.hasToken;
  if (!signedIn && !_isPublicPath(path)) return '/login';
  if (signedIn && _authPages.contains(path)) return '/';
  if (path == '/list-accommodation' ||
      path == '/add-accommodation' ||
      path == '/landlord-dashboard' ||
      path.startsWith('/landlord/')) {
    return AuthService(ApiService.shared.dio).getCurrentUser().then(
          (user) => AuthService.canManageListings(user?['userType'])
              ? null
              : '/profile',
          onError: (Object error) => '/profile',
        );
  }
  return null;
}

final _router = GoRouter(
  initialLocation: '/login',
  refreshListenable: TokenStore.instance,
  redirect: _authRedirect,
  routes: [
    ShellRoute(
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(
          path: '/',
          name: 'home',
          builder: (context, state) => Consumer(builder: (context, ref, child) {
            final user = ref.watch(_exploreUser).valueOrNull;
            return HomePage(
                firstName: user?['firstName'] as String?,
                showMatches: const {'tenant', 'student', 'both', 'admin'}
                    .contains(user?['userType']));
          }),
        ),
        GoRoute(
          path: '/accommodations',
          name: 'accommodations',
          builder: (context, state) => AccommodationsPage(
            key: ValueKey(state.uri.toString()),
            roomsOnly: state.uri.queryParameters['rooms'] == 'true',
            initialLocation: state.uri.queryParameters['location'],
          ),
        ),
        GoRoute(
          path: '/roommates',
          name: 'roommates',
          builder: (context, state) => const RoommateMatchesPage(),
        ),
        GoRoute(
          path: '/messages',
          name: 'messages',
          builder: (context, state) => const MessagesPage(),
        ),
        GoRoute(
          path: '/profile',
          name: 'profile',
          builder: (context, state) => const ProfilePage(),
        ),
      ],
    ),
    GoRoute(
      path: '/login',
      name: 'login',
      builder: (context, state) => const LoginPage(),
    ),
    GoRoute(
      path: '/reset-password',
      name: 'reset-password',
      builder: (context, state) => const ResetPasswordPage(),
    ),
    GoRoute(
      path: '/signup',
      name: 'signup',
      builder: (context, state) => const SignupPage(),
    ),
    GoRoute(
      path: '/accommodation/:id',
      name: 'accommodation-details',
      builder: (context, state) => PropertyDetailsPage(
        accommodationId: int.parse(state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/messages/conversation/:userId',
      name: 'chat',
      builder: (context, state) => ChatPage(
        otherUserId: int.parse(state.pathParameters['userId']!),
      ),
    ),
    GoRoute(
      path: '/list-accommodation',
      name: 'list-accommodation',
      builder: (context, state) => const AddAccommodationPage(),
    ),
    GoRoute(
      path: '/add-accommodation',
      name: 'add-accommodation',
      builder: (context, state) => const AddAccommodationPage(),
    ),
    GoRoute(
      path: '/applications',
      name: 'applications',
      builder: (context, state) => const ApplicationsPage(),
    ),
    GoRoute(
      path: '/saved-properties',
      builder: (context, state) => const SavedListingsPage(),
    ),
    GoRoute(
      path: '/email-settings',
      builder: (context, state) => const EmailSettingsPage(),
    ),
    GoRoute(
      path: '/roommates/profile/:id',
      builder: (context, state) =>
          RoommateProfilePage(userId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/roommate-requests',
      name: 'roommate-requests',
      builder: (context, state) => const RoommateRequestsPage(),
    ),
    GoRoute(
      path: '/tenant-preferences',
      name: 'tenant-preferences',
      builder: (context, state) => const TenantPreferencesPage(),
    ),
    GoRoute(
      path: '/landlord-dashboard',
      name: 'landlord-dashboard',
      builder: (context, state) => const LandlordDashboardPage(),
    ),
    GoRoute(
      path: '/property-matches',
      name: 'property-matches',
      builder: (context, state) => const PropertyMatchesPage(),
    ),
    GoRoute(
      path: '/landlord/applications/:accommodationId',
      name: 'listing-applications',
      builder: (context, state) => ListingApplicationsPage(
        accommodationId: int.parse(state.pathParameters['accommodationId']!),
      ),
    ),
    GoRoute(
      path: '/landlord/rooms/:accommodationId',
      name: 'manage-rooms',
      builder: (context, state) => ManageRoomsPage(
        accommodationId: int.parse(state.pathParameters['accommodationId']!),
      ),
    ),
    GoRoute(
      path: '/landlord/tenant-matches/:accommodationId',
      name: 'tenant-matches',
      builder: (context, state) => TenantMatchesPage(
        accommodationId: int.parse(state.pathParameters['accommodationId']!),
      ),
    ),
  ],
);

final _exploreUser = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) =>
    TokenStore.instance.hasToken
        ? AuthService(ref.watch(apiServiceProvider).dio).getCurrentUser()
        : null);
