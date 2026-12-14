class ListingSummary {
  const ListingSummary({
    required this.id,
    required this.pendingApplications,
    required this.availableRooms,
    required this.reservedRooms,
    required this.occupiedRooms,
    required this.views,
    required this.status,
    required this.listingStatus,
  });

  final int id;
  final int pendingApplications;
  final int availableRooms;
  final int reservedRooms;
  final int occupiedRooms;
  final int views;
  final String status;
  final String listingStatus;

  bool get isSuspended => status == 'SUSPENDED';

  factory ListingSummary.fromJson(Map<String, dynamic> json) {
    int count(String group, String key) =>
        ((json[group] as Map?)?[key] as num?)?.toInt() ?? 0;
    return ListingSummary(
      id: (json['id'] as num).toInt(),
      pendingApplications: count('applications', 'pending'),
      availableRooms: count('rooms', 'available'),
      reservedRooms: count('rooms', 'reserved'),
      occupiedRooms: count('rooms', 'occupied'),
      views: (json['viewCount'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'ACTIVE',
      listingStatus: json['listingStatus'] as String? ?? 'DRAFT',
    );
  }
}

class LandlordSummary {
  const LandlordSummary({
    required this.listings,
    required this.pendingApplications,
    required this.approvedApplications,
    required this.views,
    required this.byListing,
  });

  final int listings;
  final int pendingApplications;
  final int approvedApplications;
  final int views;
  final Map<int, ListingSummary> byListing;

  factory LandlordSummary.fromJson(Map<String, dynamic> json) {
    final totals = json['totals'] as Map<String, dynamic>? ?? const {};
    final items = (json['listings'] as List? ?? const [])
        .map((j) => ListingSummary.fromJson(j as Map<String, dynamic>));
    return LandlordSummary(
      listings: (totals['listings'] as num?)?.toInt() ?? 0,
      pendingApplications: (totals['pendingApplications'] as num?)?.toInt() ?? 0,
      approvedApplications: (totals['approvedApplications'] as num?)?.toInt() ?? 0,
      views: (totals['views'] as num?)?.toInt() ?? 0,
      byListing: {for (final item in items) item.id: item},
    );
  }
}
