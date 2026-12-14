import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/navigation/main_shell.dart';

void main() {
  test('shellIndexFor maps locations to tabs', () {
    expect(shellIndexFor(Uri.parse('/')), 0);
    expect(shellIndexFor(Uri.parse('/accommodations')), 0);
    expect(shellIndexFor(Uri.parse('/accommodations?rooms=true')), 1);
    expect(shellIndexFor(Uri.parse('/roommates')), 2);
    expect(shellIndexFor(Uri.parse('/messages')), 3);
    expect(shellIndexFor(Uri.parse('/profile')), 4);
  });

  testWidgets('bottom navigation switches between sections', (tester) async {
    Widget page(String text) => Scaffold(body: Text(text));
    final router = GoRouter(
      initialLocation: '/accommodations',
      routes: [
        ShellRoute(
          builder: (context, state, child) => MainShell(child: child),
          routes: [
            GoRoute(path: '/accommodations', builder: (_, __) => page('explore page')),
            GoRoute(path: '/roommates', builder: (_, __) => page('matches page')),
            GoRoute(path: '/messages', builder: (_, __) => page('messages page')),
            GoRoute(path: '/profile', builder: (_, __) => page('profile page')),
          ],
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('explore page'), findsOneWidget);

    await tester.tap(find.text('Matches'));
    await tester.pumpAndSettle();
    expect(find.text('matches page'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('profile page'), findsOneWidget);
  });
}
