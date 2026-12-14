import 'package:flutter_test/flutter_test.dart';
import 'package:live2share/core/models/landlord_summary.dart';

void main() {
  test('LandlordSummary parses totals and per-listing status counts', () {
    final summary = LandlordSummary.fromJson({
      'totals': {'listings': 1, 'pendingApplications': 2, 'approvedApplications': 1, 'views': 7},
      'listings': [
        {
          'id': 5,
          'status': 'SUSPENDED',
          'listingStatus': 'PUBLISHED',
          'viewCount': 7,
          'applications': {'pending': 2},
          'rooms': {'available': 1, 'reserved': 1},
        },
      ],
    });
    expect(summary.pendingApplications, 2);
    final listing = summary.byListing[5]!;
    expect(listing.pendingApplications, 2);
    expect(listing.reservedRooms, 1);
    expect(listing.occupiedRooms, 0);
    expect(listing.isSuspended, isTrue);
  });
}
