import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:live2share/core/config/map_config.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/models/room.dart';
import 'package:live2share/features/accommodations/presentation/widgets/accommodation_card.dart';
import 'package:live2share/features/accommodations/presentation/widgets/available_rooms_section.dart';
import 'package:live2share/features/accommodations/presentation/widgets/listings_map.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/features/accommodations/presentation/pages/accommodations_page.dart';

Accommodation _listing(int id, {String type = 'RENT'}) =>
    Accommodation.fromJson({
      'id': id,
      'title': 'Place $id',
      'description': 'A nice place to stay',
      'address': 'Melville, Johannesburg',
      'area': 'Melville',
      'city': 'Johannesburg',
      'province': 'Gauteng',
      'postalCode': '2109',
      'monthlyRent': type == 'SALE' ? '0.00' : '4500.00',
      'listingType': type,
      'salePrice': type == 'SALE' ? '1500000.00' : null,
      'accommodationType': 'house',
      'totalRooms': 3,
      'availableRooms': 1,
      'bathrooms': 1,
      'hasWifi': false,
      'hasParking': false,
      'petsAllowed': false,
      'landlordId': 1,
      'isActive': true,
      'createdAt': '2026-01-01T10:00:00.000Z',
      'updatedAt': '2026-01-01T10:00:00.000Z',
    });

void main() {
  test('Accommodation parses listing type and sale price, defaulting to rent',
      () {
    final sale = _listing(1, type: 'SALE');
    expect(sale.isForSale, isTrue);
    expect(sale.salePrice, 1500000);

    final legacy =
        Accommodation.fromJson({..._listing(2).toJson(), 'listingType': null});
    expect(legacy.isForSale, isFalse);
  });

  test('Accommodation location is optional and parsed from strings or numbers',
      () {
    expect(_listing(1).hasLocation, isFalse);
    final located = Accommodation.fromJson(
        {..._listing(1).toJson(), 'latitude': '-26.20', 'longitude': 28.04});
    expect(located.hasLocation, isTrue);
    expect(located.latitude, -26.2);
  });

  test('MapConfig has no tiles in release unless configured', () {
    expect(
        MapConfig.resolve(template: '', attribution: '', isRelease: true)
            .isAvailable,
        isFalse);
    expect(
        MapConfig.resolve(template: '', attribution: '', isRelease: false)
            .isAvailable,
        isTrue);
    final c = MapConfig.resolve(
        template: 'https://t/{z}/{x}/{y}.png',
        attribution: 'X',
        isRelease: true);
    expect(c.isAvailable, isTrue);
    expect(c.attribution, 'X');
  });

  testWidgets('map shows a fallback when tiles are not configured',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListingsMap(
          items: [_listing(1)],
          onOpen: (_) {},
          onSearchArea: (_) {},
          config: const MapConfig(tileUrlTemplate: null, attribution: ''),
        ),
      ),
    ));
    expect(find.textContaining('map is not available'), findsOneWidget);
  });

  testWidgets(
      'loads the next page on scroll and refetches when the type changes',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final calls = <({int offset, String? type, String? sort})>[];
    Future<AccommodationPage> fetcher({
      String? city,
      String? accommodationType,
      double? minRent,
      double? maxRent,
      int? availableRooms,
      String? university,
      String? listingType,
      bool roomsOnly = false,
      String? bbox,
      String? sortBy,
      int limit = 20,
      int offset = 0,
    }) async {
      calls.add((offset: offset, type: listingType, sort: sortBy));
      final count = listingType == 'SALE' ? 1 : 25;
      final ids = [
        for (var i = offset; i < count && i < offset + limit; i++) i + 1
      ];
      return AccommodationPage(
        items: [
          for (final id in ids) _listing(id, type: listingType ?? 'RENT')
        ],
        total: count,
      );
    }

    await tester
        .pumpWidget(MaterialApp(home: AccommodationsPage(fetcher: fetcher)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, [(offset: 0, type: null, sort: null)]);

    await tester.drag(find.byType(ListView).last, const Offset(0, -20000));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls.last.offset, 20);
    await tester.drag(find.byType(ListView).last, const Offset(0, -20000));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Place 25'), findsOneWidget);

    await tester.tap(find.text('Buy'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls.last, (offset: 0, type: 'SALE', sort: null));
    expect(find.text('for sale'), findsOneWidget);
    expect(find.text('Place 1'), findsOneWidget);
    expect(find.text('Place 25'), findsNothing);

    await tester.tap(find.byTooltip('Sort properties'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Price: low to high'));
    await tester.pumpAndSettle();
    expect(calls.last, (offset: 0, type: 'SALE', sort: 'price_asc'));
  });

  testWidgets(
      'room cards use individual rent and never substitute property rent',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rand =
        NumberFormat.currency(locale: 'en_ZA', symbol: 'R', decimalDigits: 0);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        availableRoomsProvider(1).overrideWith((ref) async => const [
              Room(
                  id: 1, accommodationId: 1, name: 'Room A', monthlyRent: 3200),
            ]),
        availableRoomsProvider(2).overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
          home: Scaffold(
              body: ListView(children: [
        for (final id in [1, 2])
          AccommodationCard(
              accommodation: _listing(id), roomsOnly: true, onTap: () {}),
      ]))),
    ));
    await tester.pumpAndSettle();
    expect(
        find.text('From ${rand.format(3200)} / room / month'), findsOneWidget);
    expect(find.text('View room details'), findsOneWidget);
    expect(find.textContaining(rand.format(4500)), findsNothing);
  });
}
