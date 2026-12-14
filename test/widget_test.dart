// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:live2share/core/storage/token_store.dart';
import 'package:live2share/core/theme/app_theme.dart';
import 'package:live2share/features/profile/presentation/pages/profile_page.dart';
import 'package:live2share/features/roommates/presentation/pages/roommate_profile_page.dart';
import 'package:live2share/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LiveHttpOverrides extends HttpOverrides {}

Widget _withApi(Widget page, Object Function(RequestOptions) respond) {
  final api = ApiService();
  api.dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) {
      handler
          .resolve(Response(requestOptions: options, data: respond(options)));
    },
  ));
  return ProviderScope(
    overrides: [apiServiceProvider.overrideWithValue(api)],
    child: MaterialApp(theme: AppTheme.lightTheme, home: page),
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TokenStore.instance.useBackend(MemoryTokenBackend());
  });

  testWidgets('app loads the login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const StudentShareApp());

    expect(find.text('Live2Share'), findsWidgets);
    expect(find.text('Find your perfect accommodation'), findsOneWidget);
  });

  test('legacy SharedPreferences token is migrated into the token store',
      () async {
    SharedPreferences.setMockInitialValues({'auth_token': 'old-token'});
    await TokenStore.instance.useBackend(MemoryTokenBackend());
    await TokenStore.instance.load();

    expect(TokenStore.instance.hasToken, isTrue);
    expect(await TokenStore.instance.read(), 'old-token');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('auth_token'), isNull);
  });

  testWidgets('tenant profile fits a small screen with large text',
      (tester) async {
    await TokenStore.instance.save('test-token');
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_withApi(const ProfilePage(), (request) {
      expect(request.uri.path, '/api/auth/me');
      expect(request.headers['Authorization'], 'Bearer test-token');
      return {
        'id': 1,
        'firstName': 'A long first name',
        'lastName': 'A long surname',
        'email': 'tenant@example.com',
        'userType': 'tenant',
      };
    }));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('A long first name A long surname'), findsOneWidget);
    expect(find.text('Find a roommate'), findsOneWidget);
    expect(find.text('Roommate requests'), findsOneWidget);
    expect(find.text('Student Information'), findsNothing);
    expect(find.text('Living preferences'), findsNothing);
  });

  testWidgets('roommate detail displays the API score and sends a request',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    var sent = false;
    await tester
        .pumpWidget(_withApi(const RoommateProfilePage(userId: 7), (request) {
      if (request.method == 'POST') {
        expect(request.uri.path, '/api/roommates/requests');
        expect(request.data, {'targetUserId': 7});
        sent = true;
        return {'id': 42};
      }
      expect(request.uri.path, '/api/roommates/compatibility/7');
      return {
        'user': {'id': 7, 'firstName': 'Test', 'lastName': 'Roommate'},
        'score': 92,
        'factors': [
          {'key': 'budget', 'weight': 25, 'score': 80},
          {'key': 'routine', 'weight': 10, 'score': null},
        ],
      };
    }));
    await tester.pumpAndSettle();

    expect(find.text('92% preference match'), findsOneWidget);
    expect(find.text('Budget (25% weight): 80%'), findsNothing);
    await tester.ensureVisible(find.text('How this was calculated'));
    await tester.tap(find.text('How this was calculated'));
    await tester.pumpAndSettle();
    expect(find.text('Budget (25% weight): 80%'), findsOneWidget);
    expect(
        find.text('Daily routine (10% weight): Not compared'), findsOneWidget);
    await tester.tap(find.text('Send request'));
    await tester.pumpAndSettle();
    expect(sent, isTrue);
    expect(find.text('Request sent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Flutter can log in and send a roommate request via the API', (
    tester,
  ) async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _LiveHttpOverrides();
    addTearDown(() => HttpOverrides.global = previousOverrides);
    SharedPreferences.setMockInitialValues({});
    final api = ApiService();
    final unique = DateTime.now().millisecondsSinceEpoch;
    final login = 'browser_$unique@example.com';
    const password = 'BrowserFixture123!';
    await tester.runAsync(() async {
      for (final (email, firstName) in [
        (login, 'Browser'),
        ('candidate_$unique@example.com', 'Candidate $unique'),
      ]) {
        final registration = await api.post('/auth/register', data: {
          'email': email,
          'username': email.split('@').first,
          'password': password,
          'firstName': firstName,
          'lastName': 'Tester',
          'userType': 'tenant',
        });
        await api.dio.put(
          '/users/me/preferences',
          data: {'monthlyBudget': 4500, 'preferredCity': 'Test city $unique'},
          options: Options(
            headers: {'Authorization': 'Bearer ${registration.data['token']}'},
          ),
        );
      }
    });

    Future<void> waitFor(Finder finder) async {
      for (var attempt = 0; attempt < 50; attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.hitTestable().evaluate().isNotEmpty) return;
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
      }
      expect(finder.hitTestable(), findsOneWidget);
    }

    await tester.pumpWidget(ProviderScope(
      overrides: [apiServiceProvider.overrideWithValue(api)],
      child: const StudentShareApp(),
    ));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), login);
    await tester.enterText(fields.at(1), password);
    final loginButton = find.text('Login');
    await tester.ensureVisible(loginButton);
    await tester.tap(loginButton);
    final profile = find.byIcon(Icons.person_outline);
    await waitFor(profile);
    await tester.tap(profile);
    final roommates = find.widgetWithText(ListTile, 'Find a roommate');
    await waitFor(roommates);
    await tester.tap(roommates);
    final candidate = find.text('Candidate $unique Tester');
    await waitFor(candidate);
    await tester.tap(candidate);
    await waitFor(find.text('100% preference match'));
    await tester.tap(find.text('Send request'));
    await waitFor(find.text('Request sent'));
    api.dio.close(force: true);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  }, skip: !const bool.fromEnvironment('LIVE_API_SMOKE'));
}
