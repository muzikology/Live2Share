import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/services/listings_api.dart';

class PropertyMatchesPage extends StatefulWidget {
  const PropertyMatchesPage({super.key});

  @override
  State<PropertyMatchesPage> createState() => _PropertyMatchesPageState();
}

class _PropertyMatchesPageState extends State<PropertyMatchesPage> {
  bool _isLoading = true;
  List<AccommodationMatch> _matches = [];
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadMatches();
  }

  Future<void> _loadMatches() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final preferences = await ListingsApi.getTenantPreferences();
      final shortlist = await ListingsApi.getAccommodationMatches(
        city: preferences['preferredCity']?.toString(),
        suburbs: (preferences['preferredSuburbs'] is List)
            ? (preferences['preferredSuburbs'] as List).join(',')
            : null,
        maxBudget: (preferences['monthlyBudget'] is num)
            ? (preferences['monthlyBudget'] as num).round()
            : int.tryParse(preferences['monthlyBudget']?.toString() ?? ''),
        minBedrooms: (preferences['minBedrooms'] is num)
            ? (preferences['minBedrooms'] as num).toInt()
            : int.tryParse(preferences['minBedrooms']?.toString() ?? ''),
        needsParking: preferences['needsParking'] == true ? true : null,
        fibreRequired: preferences['fibreRequired'] == true ? true : null,
        furnishedRequired: preferences['furnishedRequired'] == true ? true : null,
        pets: preferences['pets'] == true ? true : null,
      );

      if (!mounted) return;
      setState(() {
        _matches = shortlist;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Property matches'),
        actions: [
          IconButton(
            onPressed: _loadMatches,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadMatches,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage.isNotEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline, size: 56, color: Colors.red),
                          const SizedBox(height: 16),
                          Text(
                            'Unable to load matches',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: () => context.go('/tenant-preferences'),
                            icon: const Icon(Icons.edit),
                            label: const Text('Update preferences'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _matches.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.search_off, size: 56, color: Colors.grey),
                              const SizedBox(height: 16),
                              const Text(
                                'No property matches yet',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Update your tenant preferences to broaden the search.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 20),
                              ElevatedButton.icon(
                                onPressed: () => context.go('/tenant-preferences'),
                                icon: const Icon(Icons.tune),
                                label: const Text('Edit preferences'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _matches.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = _matches[index];
                          final accommodation = item.accommodation;

                          return Card(
                            child: InkWell(
                              onTap: () => context.go('/accommodation/${accommodation.id}'),
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            accommodation.title,
                                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.green.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '${item.matchScore}% match',
                                            style: const TextStyle(
                                              color: Colors.green,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '${accommodation.area}, ${accommodation.city}',
                                      style: const TextStyle(color: Colors.grey),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Icon(Icons.house_outlined, size: 16, color: Colors.blueGrey),
                                        const SizedBox(width: 6),
                                        Text(accommodation.accommodationType.displayName),
                                        const SizedBox(width: 16),
                                        Icon(Icons.bed, size: 16, color: Colors.blueGrey),
                                        const SizedBox(width: 6),
                                        Text('${accommodation.availableRooms} rooms available'),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Icon(Icons.attach_money, size: 16, color: Colors.green),
                                        const SizedBox(width: 6),
                                        Text('R ${accommodation.monthlyRent.toStringAsFixed(0)} / month'),
                                      ],
                                    ),
                                    if (accommodation.amenities.isNotEmpty) ...[
                                      const SizedBox(height: 12),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: accommodation.amenities
                                            .take(4)
                                            .map((amenity) => Chip(
                                                  label: Text(amenity),
                                                  visualDensity: VisualDensity.compact,
                                                ))
                                            .toList(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}
