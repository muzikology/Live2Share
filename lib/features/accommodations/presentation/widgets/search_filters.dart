import 'package:flutter/material.dart';
import 'package:live2share/core/widgets/location_autocomplete_field.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import '../pages/accommodations_page.dart';

class SearchFiltersWidget extends StatefulWidget {
  const SearchFiltersWidget({
    super.key,
    required this.onFiltersChanged,
    this.initialLocation,
    this.roomsOnly = false,
  });

  final ValueChanged<SearchFilters?> onFiltersChanged;
  final String? initialLocation;
  final bool roomsOnly;

  @override
  State<SearchFiltersWidget> createState() => _SearchFiltersWidgetState();
}

class _SearchFiltersWidgetState extends State<SearchFiltersWidget> {
  late final _location = TextEditingController(text: widget.initialLocation);
  SearchFilters _filters = const SearchFilters();

  static const _types = {
    'house': 'House',
    'apartment': 'Apartment / flat',
    'commune': 'Commune',
    'backyard_room': 'Backyard room',
  };
  static const _universities = [
    'University of Cape Town',
    'University of the Witwatersrand',
    'University of KwaZulu-Natal',
    'Stellenbosch University',
    'University of Pretoria',
    'University of Johannesburg',
  ];

  @override
  void dispose() {
    _location.dispose();
    super.dispose();
  }

  void _apply() {
    final location = _location.text.trim();
    widget.onFiltersChanged(SearchFilters(
      location: location.isEmpty ? null : location,
      accommodationType: _filters.accommodationType,
      university: _filters.university,
      minRent: _filters.minRent,
      maxRent: _filters.maxRent,
      availableRooms: _filters.availableRooms,
    ));
  }

  Future<void> _openFilters() async {
    var type = _filters.accommodationType;
    var university = _filters.university;
    var min = _filters.minRent;
    var max = _filters.maxRent;
    var rooms = _filters.availableRooms;
    final form = GlobalKey<FormState>();
    final filters = await showModalBottomSheet<SearchFilters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  MarketHeading(
                      title: 'Narrow your search',
                      detail: widget.roomsOnly
                          ? 'Price filters apply to the property, not individual rooms.'
                          : 'Filter by type, price, rooms or nearby campus.'),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Property type'),
                    items: [
                      const DropdownMenuItem(child: Text('Any type')),
                      for (final entry in _types.entries)
                        DropdownMenuItem(
                            value: entry.key, child: Text(entry.value)),
                    ],
                    onChanged: (value) => type = value,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: university,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Near university'),
                    items: [
                      const DropdownMenuItem(child: Text('Any university')),
                      for (final uni in _universities)
                        DropdownMenuItem(
                            value: uni,
                            child: Text(uni, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (value) => university = value,
                  ),
                  const SizedBox(height: 12),
                  for (final (label, initial) in [
                    ('Minimum price', min),
                    ('Maximum price', max)
                  ]) ...[
                    TextFormField(
                      initialValue: initial?.toString(),
                      decoration:
                          InputDecoration(labelText: label, prefixText: 'R '),
                      keyboardType: TextInputType.number,
                      onChanged: (value) {
                        if (label == 'Minimum price') {
                          min = double.tryParse(value);
                        } else {
                          max = double.tryParse(value);
                        }
                      },
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final number = double.tryParse(value);
                        if (number == null || !number.isFinite || number < 0) {
                          return 'Enter a valid price';
                        }
                        if (min != null && max != null && max! < min!) {
                          return 'Check the minimum and maximum';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  DropdownButtonFormField<int>(
                    initialValue: rooms,
                    decoration:
                        const InputDecoration(labelText: 'Available rooms'),
                    items: [
                      const DropdownMenuItem(child: Text('Any')),
                      for (var i = 1; i <= 5; i++)
                        DropdownMenuItem(value: i, child: Text('$i+')),
                    ],
                    onChanged: (value) => rooms = value,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: () {
                        if (!form.currentState!.validate()) return;
                        Navigator.pop(
                            context,
                            SearchFilters(
                                accommodationType: type,
                                university: university,
                                minRent: min,
                                maxRent: max,
                                availableRooms: rooms));
                      },
                      child: const Text('Apply filters')),
                  TextButton(
                      onPressed: () =>
                          Navigator.pop(context, const SearchFilters()),
                      child: const Text('Reset filters')),
                ],
              )),
        ),
      ),
    );
    if (!mounted || filters == null) return;
    setState(() => _filters = filters);
    _apply();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(children: [
          LocationAutocompleteField(
              controller: _location,
              labelText: 'City or suburb',
              hintText: 'e.g. Melville, Johannesburg',
              onPlaceSelected: (place) => _apply()),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            TextButton.icon(
                onPressed: _apply,
                icon: const Icon(Icons.search_rounded),
                label: const Text('Search')),
            TextButton.icon(
                onPressed: _openFilters,
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Filters')),
            TextButton(
                onPressed: () {
                  _location.clear();
                  setState(() => _filters = const SearchFilters());
                  widget.onFiltersChanged(null);
                },
                child: const Text('Clear')),
          ]),
        ]),
      );
}
