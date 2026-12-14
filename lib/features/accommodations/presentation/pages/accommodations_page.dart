import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/features/accommodations/presentation/widgets/accommodation_card.dart';
import 'package:live2share/features/accommodations/presentation/widgets/search_filters.dart';

final accommodationsProvider =
    FutureProvider.family<List<Accommodation>, (SearchFilters?, bool)>(
        (ref, search) async {
  final (filters, roomsOnly) = search;
  return ListingsApi.getAccommodations(
    city: filters?.location,
    accommodationType: filters?.accommodationType,
    minRent: filters?.minRent,
    maxRent: filters?.maxRent,
    availableRooms: filters?.availableRooms,
    university: filters?.university,
    roomsOnly: roomsOnly,
  );
});

class AccommodationsPage extends ConsumerStatefulWidget {
  const AccommodationsPage({super.key, this.roomsOnly = false});

  final bool roomsOnly;

  @override
  ConsumerState<AccommodationsPage> createState() => _AccommodationsPageState();
}

class _AccommodationsPageState extends ConsumerState<AccommodationsPage> {
  SearchFilters? _currentFilters;

  @override
  Widget build(BuildContext context) {
    final search = accommodationsProvider((_currentFilters, widget.roomsOnly));
    final accommodationsAsync = ref.watch(search);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/'),
          icon: Icon(
            Icons.home_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          tooltip: 'Home',
        ),
        title: Text(widget.roomsOnly ? 'Rooms to rent' : 'Places to live'),
        actions: [
          IconButton(
            onPressed: () => context.go('/list-accommodation'),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          SearchFiltersWidget(
            onFiltersChanged: (filters) {
              setState(() {
                _currentFilters = filters;
              });
            },
          ),
          Expanded(
            child: accommodationsAsync.when(
              data: (accommodations) {
                if (accommodations.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 64,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'No places found',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Try adjusting your search filters',
                          style: TextStyle(
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () => ref.refresh(search.future),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: accommodations.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: AccommodationCard(
                          accommodation: accommodations[index],
                          onTap: () => context
                              .go('/accommodation/${accommodations[index].id}'),
                        ),
                      );
                    },
                  ),
                );
              },
              loading: () => const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Finding places for you...'),
                  ],
                ),
              ),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 64,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Could not load places',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(search),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SearchFilters {
  final String? location;
  final String? accommodationType;
  final double? minRent;
  final double? maxRent;
  final int? availableRooms;
  final String? university;

  const SearchFilters({
    this.location,
    this.accommodationType,
    this.minRent,
    this.maxRent,
    this.availableRooms,
    this.university,
  });
}
