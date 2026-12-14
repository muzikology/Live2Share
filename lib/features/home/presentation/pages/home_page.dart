import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:live2share/core/theme/app_theme.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import 'package:live2share/features/accommodations/presentation/widgets/accommodation_card.dart';
import 'package:live2share/features/roommates/presentation/pages/roommate_matches_page.dart';

final _discoveryProvider =
    FutureProvider.autoDispose.family<AccommodationPage, bool>(
  (ref, roomsOnly) => ListingsApi.getAccommodations(
    roomsOnly: roomsOnly,
    listingType: roomsOnly ? 'RENT' : null,
    sortBy: 'newest',
    limit: 3,
  ),
);

final _suggestions =
    FutureProvider.autoDispose<List<RoommateMatch>>((ref) async {
  final response =
      await ref.watch(apiServiceProvider).get('/roommates/potential');
  final matches = (response.data as List)
      .map((item) =>
          RoommateMatch.fromJson(Map<String, dynamic>.from(item as Map)))
      .where((item) => item.compatibilityScore != null)
      .toList();
  matches
      .sort((a, b) => b.compatibilityScore!.compareTo(a.compatibilityScore!));
  return matches.take(2).toList();
});

class _Neighbourhood extends CustomPainter {
  const _Neighbourhood();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = AppTheme.tealTint.withValues(alpha: 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    final accent = Paint()..color = AppTheme.secondaryColor;
    canvas.drawCircle(const Offset(221, 36), 17, accent);
    final houses = Path()
      ..moveTo(13, 165)
      ..lineTo(265, 165)
      ..moveTo(25, 165)
      ..lineTo(25, 104)
      ..lineTo(72, 67)
      ..lineTo(119, 104)
      ..lineTo(119, 165)
      ..moveTo(119, 111)
      ..lineTo(173, 65)
      ..lineTo(235, 111)
      ..lineTo(235, 165)
      ..moveTo(62, 165)
      ..lineTo(62, 125)
      ..lineTo(82, 125)
      ..lineTo(82, 165)
      ..moveTo(162, 165)
      ..lineTo(162, 126)
      ..lineTo(184, 126)
      ..lineTo(184, 165);
    canvas.drawPath(houses, ink);
    canvas.drawRect(const Rect.fromLTWH(38, 107, 15, 16), ink);
    canvas.drawRect(const Rect.fromLTWH(198, 104, 20, 20), ink);
    canvas.drawCircle(const Offset(72, 95), 5, accent);
  }

  @override
  bool shouldRepaint(covariant _Neighbourhood oldDelegate) => false;
}

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key, this.firstName, this.showMatches = false});
  final String? firstName;
  final bool showMatches;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final _location = TextEditingController();

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  void _browse() {
    final location = _location.text.trim();
    context.push(Uri(
            path: '/accommodations',
            queryParameters: location.isEmpty ? null : {'location': location})
        .toString());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstName = widget.firstName?.trim();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: MarketWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Icon(Icons.roofing_rounded, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text('Live2Share',
                          style: theme.textTheme.titleLarge)),
                  IconButton(
                      tooltip: 'Your profile',
                      onPressed: () => context.go('/profile'),
                      icon: const Icon(Icons.person_outline_rounded)),
                ]),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      borderRadius: BorderRadius.circular(26)),
                  child: LayoutBuilder(builder: (context, constraints) {
                    final heroContent = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              firstName == null || firstName.isEmpty
                                  ? 'JOHANNESBURG & BEYOND'
                                  : 'Welcome, $firstName',
                              style: theme.textTheme.labelLarge
                                  ?.copyWith(color: AppTheme.tealTint)),
                          const SizedBox(height: 10),
                          Semantics(
                              header: true,
                              child: Text('Find your space.\nMeet your people.',
                                  style: theme.textTheme.displaySmall
                                      ?.copyWith(color: Colors.white))),
                          const SizedBox(height: 12),
                          Text(
                              'Discover a home, a room or the right people to share with.',
                              style: theme.textTheme.bodyLarge
                                  ?.copyWith(color: AppTheme.tealTint)),
                          const SizedBox(height: 20),
                          TextField(
                            controller: _location,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (value) => _browse(),
                            decoration: InputDecoration(
                              labelText: 'City or suburb',
                              prefixIcon:
                                  const Icon(Icons.location_on_outlined),
                              suffixIcon: IconButton(
                                  tooltip: 'Search properties',
                                  onPressed: _browse,
                                  icon: const Icon(Icons.search_rounded)),
                            ),
                          ),
                        ]);
                    if (constraints.maxWidth < 740) return heroContent;
                    return Row(children: [
                      Expanded(child: heroContent),
                      const SizedBox(width: 32),
                      const ExcludeSemantics(
                          child: SizedBox(
                        width: 280,
                        height: 190,
                        child: CustomPaint(painter: _Neighbourhood()),
                      )),
                    ]);
                  }),
                ),
                const SizedBox(height: 28),
                const MarketHeading(
                    title: 'What are you looking for?',
                    detail: 'Start with the journey that fits today.'),
                const SizedBox(height: 14),
                LayoutBuilder(builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  return Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final (label, detail, icon, path, accent) in const [
                      (
                        'Find a place',
                        'Rent or buy an apartment or house.',
                        Icons.apartment_rounded,
                        '/accommodations',
                        false
                      ),
                      (
                        'Find a room',
                        'Browse rooms in existing shared homes.',
                        Icons.bed_outlined,
                        '/accommodations?rooms=true',
                        false
                      ),
                      (
                        'Find your people',
                        'Find compatible roommates before choosing a home together.',
                        Icons.people_alt_outlined,
                        '/roommates',
                        true
                      ),
                    ])
                      SizedBox(
                        width: wide
                            ? (constraints.maxWidth - 24) / 3
                            : constraints.maxWidth,
                        child: Card(
                          color: accent
                              ? theme.colorScheme.primaryContainer
                              : null,
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            leading: Container(
                              alignment: Alignment.center,
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: accent
                                    ? AppTheme.primaryColor
                                    : theme.colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(icon,
                                  size: 25,
                                  color: accent
                                      ? AppTheme.tealTint
                                      : theme.colorScheme.onPrimaryContainer),
                            ),
                            title:
                                Text(label, style: theme.textTheme.titleMedium),
                            subtitle: Text(detail),
                            trailing: const Icon(Icons.arrow_forward_rounded),
                            onTap: () => context.push(path),
                          ),
                        ),
                      ),
                  ]);
                }),
                if (widget.showMatches) _suggestedPeople(context),
                const SizedBox(height: 28),
                _inventory(context, false),
                const SizedBox(height: 28),
                _inventory(context, true),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _suggestedPeople(BuildContext context) {
    final suggestions = ref.watch(_suggestions).valueOrNull;
    if (suggestions == null || suggestions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 24),
      const MarketHeading(
          title: 'People you might share well with',
          detail: 'Based on shared preferences, not a safety assessment.'),
      const SizedBox(height: 10),
      for (final match in suggestions)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: ClipOval(
                child: SizedBox.square(
                    dimension: 44,
                    child: MarketPhoto(
                        url: match.user.profileImage,
                        icon: Icons.person_outline))),
            title: Text(match.user.fullName.trim()),
            subtitle: Text('${match.compatibilityScore}% preference match'),
            trailing: const Icon(Icons.arrow_forward_rounded),
            onTap: () => context.push('/roommates/profile/${match.user.id}'),
          ),
        ),
    ]);
  }

  Widget _inventory(BuildContext context, bool rooms) {
    final inventory = ref.watch(_discoveryProvider(rooms));
    final path = rooms ? '/accommodations?rooms=true' : '/accommodations';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MarketHeading(
          title: rooms ? 'Homes with rooms' : 'Discover properties',
          detail: rooms
              ? 'Explore available rooms in these shared homes.'
              : 'Recently listed places to rent or buy.'),
      const SizedBox(height: 12),
      inventory.when(
        loading: () => const MarketSkeleton(),
        error: (error, stack) => MarketState(
            icon: Icons.cloud_off_outlined,
            title: 'Listings unavailable',
            detail: 'Try loading these listings again.',
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(_discoveryProvider(rooms))),
        data: (page) => page.items.isEmpty
            ? const MarketState(
                icon: Icons.search_off_rounded,
                title: 'Nothing listed here yet',
                detail: 'Check back for new listings.')
            : LayoutBuilder(builder: (context, constraints) {
                final width = constraints.maxWidth >= 820
                    ? (constraints.maxWidth - 24) / 3
                    : constraints.maxWidth;
                return Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final listing in page.items)
                    SizedBox(
                        width: width,
                        child: AccommodationCard(
                          accommodation: listing,
                          roomsOnly: rooms,
                          onTap: () =>
                              context.push('/accommodation/${listing.id}'),
                        )),
                ]);
              }),
      ),
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              onPressed: () => context.push(path),
              icon: const Icon(Icons.arrow_forward_rounded),
              label:
                  Text(rooms ? 'Browse all rooms' : 'Browse all properties'))),
    ]);
  }
}
