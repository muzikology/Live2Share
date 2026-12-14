import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import 'package:live2share/features/accommodations/presentation/widgets/accommodation_card.dart';
import 'package:live2share/features/accommodations/presentation/widgets/listings_map.dart';
import 'package:live2share/features/accommodations/presentation/widgets/search_filters.dart';

typedef AccommodationFetcher = Future<AccommodationPage> Function({
  String? city,
  String? accommodationType,
  double? minRent,
  double? maxRent,
  int? availableRooms,
  String? university,
  String? listingType,
  bool roomsOnly,
  String? bbox,
  String? sortBy,
  int limit,
  int offset,
});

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

class AccommodationsPage extends StatefulWidget {
  const AccommodationsPage({
    super.key,
    this.roomsOnly = false,
    this.initialLocation,
    this.fetcher = ListingsApi.getAccommodations,
  });

  final bool roomsOnly;
  final String? initialLocation;

  /// Overridable so tests can supply pages without a server.
  final AccommodationFetcher fetcher;

  @override
  State<AccommodationsPage> createState() => _AccommodationsPageState();
}

class _AccommodationsPageState extends State<AccommodationsPage> {
  static const _pageSize = 20;

  final _scroll = ScrollController();
  final List<Accommodation> _items = [];
  SearchFilters? _filters;
  String? _listingType; // null = all, otherwise RENT or SALE
  String? _bbox; // south,west,north,east of a "search this area" request
  String? _sortBy;
  bool _showMap = false;
  int _total = 0;
  bool _loading = false;
  Object? _error;
  // Incremented on each new search so a slow earlier response cannot overwrite a newer one.
  int _generation = 0;

  bool get _hasMore => _items.length < _total;

  @override
  void initState() {
    super.initState();
    _filters = SearchFilters(location: widget.initialLocation);
    _scroll.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 300 &&
        _hasMore &&
        !_loading &&
        _error == null) {
      _load();
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _generation++;
      _items.clear();
      _total = 0;
    }
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final location = _filters?.location;
      Future<AccommodationPage> search(String? city) => widget.fetcher(
            city: city,
            accommodationType: _filters?.accommodationType,
            minRent: _filters?.minRent,
            maxRent: _filters?.maxRent,
            availableRooms: _filters?.availableRooms,
            university: _filters?.university,
            listingType: widget.roomsOnly ? 'RENT' : _listingType,
            roomsOnly: widget.roomsOnly,
            bbox: _bbox,
            sortBy: _sortBy,
            limit: _pageSize,
            offset: _items.length,
          );
      var page = await search(location);
      if (!mounted || generation != _generation) return;
      if (page.total == 0 &&
          location != null &&
          !location.contains(',') &&
          location.toLowerCase() != 'johannesburg') {
        page = await search('$location, Johannesburg');
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
            onPressed: () => setState(() => _showMap = !_showMap),
            icon: Icon(_showMap ? Icons.view_list : Icons.map_outlined),
            tooltip: _showMap ? 'List view' : 'Map view',
          ),
          if (!widget.roomsOnly)
            PopupMenuButton<String>(
              tooltip: 'Sort properties',
              icon: const Icon(Icons.sort_rounded),
              initialValue: _sortBy ?? 'relevance',
              itemBuilder: (context) => const [
                PopupMenuItem(
                    value: 'relevance', child: Text('Recommended order')),
                PopupMenuItem(value: 'newest', child: Text('Newest first')),
                PopupMenuItem(
                    value: 'price_asc', child: Text('Price: low to high')),
                PopupMenuItem(
                    value: 'price_desc', child: Text('Price: high to low')),
              ],
              onSelected: (value) {
                _sortBy = value;
                _load(reset: true);
              },
            ),
        ],
      ),
      body: MarketWidth(
          maxWidth: 860,
          child: Column(
            children: [
              SearchFiltersWidget(
                initialLocation: widget.initialLocation,
                roomsOnly: widget.roomsOnly,
                onFiltersChanged: (filters) {
                  _filters = filters;
                  _load(reset: true);
                },
              ),
              if (!widget.roomsOnly) _buildListingTypeFilter(),
              if (_bbox != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Expanded(
                          child: Text('Showing the selected map area')),
                      TextButton(
                        onPressed: () {
                          _bbox = null;
                          _load(reset: true);
                        },
                        child: const Text('Clear area'),
                      ),
                    ],
                  ),
                ),
              if (_showMap)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Locations are approximate. Exact addresses are shared by the owner.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              Expanded(child: _showMap ? _buildMap() : _buildBody(context)),
            ],
          )),
    );
  }

  Widget _buildMap() {
    return ListingsMap(
      items: _items,
      onOpen: (a) => context.go('/accommodation/${a.id}'),
      onSearchArea: (b) {
        _bbox = '${b.south},${b.west},${b.north},${b.east}';
        _load(reset: true);
      },
    );
  }

  Widget _buildListingTypeFilter() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SegmentedButton<String?>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: null, label: Text('All')),
          ButtonSegment(value: 'RENT', label: Text('Rent')),
          ButtonSegment(value: 'SALE', label: Text('Buy')),
        ],
        selected: {_listingType},
        onSelectionChanged: (selection) {
          _listingType = selection.first;
          _load(reset: true);
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_items.isEmpty && _loading) {
      return const Padding(
          padding: EdgeInsets.all(16), child: MarketSkeleton());
    }

    if (_items.isEmpty && _error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Could not load places',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _load(reset: true),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 64, color: Colors.grey),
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
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        itemCount: _items.length + (_hasMore || _error != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _items.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: _error != null
                    ? TextButton(
                        onPressed: _load,
                        child: const Text('Could not load more. Tap to retry'),
                      )
                    : const CircularProgressIndicator(),
              ),
            );
          }
          final accommodation = _items[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: AccommodationCard(
              accommodation: accommodation,
              roomsOnly: widget.roomsOnly,
              onTap: () => context.go('/accommodation/${accommodation.id}'),
            ),
          );
        },
      ),
    );
  }
}
