import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon, this.location);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String location;
}

const _destinations = [
  _Destination('Explore', Icons.explore_outlined, Icons.explore, '/'),
  _Destination(
      'Rooms', Icons.bed_outlined, Icons.bed, '/accommodations?rooms=true'),
  _Destination('Matches', Icons.people_outline, Icons.people, '/roommates'),
  _Destination(
      'Messages', Icons.chat_bubble_outline, Icons.chat_bubble, '/messages'),
  _Destination('Profile', Icons.person_outline, Icons.person, '/profile'),
];

/// Which tab a location belongs to. The home page counts as Explore.
int shellIndexFor(Uri uri) {
  final path = uri.path;
  if (path == '/accommodations') {
    return uri.queryParameters['rooms'] == 'true' ? 1 : 0;
  }
  if (path.startsWith('/roommate')) return 2;
  if (path.startsWith('/messages')) return 3;
  if (path == '/profile') return 4;
  return 0;
}

/// Persistent bottom navigation around the main sections of the app.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final index = shellIndexFor(GoRouterState.of(context).uri);
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          final location = _destinations[i].location;
          if (GoRouterState.of(context).uri.toString() != location) {
            context.go(location);
          }
        },
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
