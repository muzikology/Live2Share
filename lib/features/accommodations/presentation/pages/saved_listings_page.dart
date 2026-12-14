import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import '../widgets/accommodation_card.dart';

class SavedListingsPage extends StatefulWidget {
  const SavedListingsPage({super.key});

  @override
  State<SavedListingsPage> createState() => _SavedListingsPageState();
}

class _SavedListingsPageState extends State<SavedListingsPage> {
  late Future<List<Accommodation>> _listings = ListingsApi.getSavedListings();

  Future<void> _refresh() async {
    setState(() => _listings = ListingsApi.getSavedListings());
    await _listings.then<void>((listings) {}, onError: (Object error) {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Saved properties')),
        body: MarketWidth(
            maxWidth: 720,
            child: FutureBuilder(
              future: _listings,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                      padding: EdgeInsets.all(16), child: MarketSkeleton());
                }
                if (snapshot.hasError) {
                  return Center(
                      child: MarketState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Could not load saved properties',
                          detail: 'Check your connection and try again.',
                          actionLabel: 'Retry',
                          onAction: _refresh));
                }
                final listings = snapshot.data ?? const <Accommodation>[];
                if (listings.isEmpty) {
                  return Center(
                      child: MarketState(
                          icon: Icons.bookmark_border_rounded,
                          title: 'Save a place for later',
                          detail: 'Tap the heart on a property to see it here.',
                          actionLabel: 'Browse properties',
                          onAction: () => context.go('/accommodations')));
                }
                return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      itemCount: listings.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) => AccommodationCard(
                        accommodation: listings[index],
                        onTap: () async {
                          await context
                              .push('/accommodation/${listings[index].id}');
                          if (mounted) await _refresh();
                        },
                      ),
                    ));
              },
            )),
      );
}
