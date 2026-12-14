class Room {
  const Room({
    required this.id,
    required this.accommodationId,
    required this.name,
    required this.monthlyRent,
    this.deposit,
    this.sizeSqm,
    this.furnished = false,
    this.hasPrivateBathroom = false,
    this.images = const [],
    this.status = 'available',
    this.availableFrom,
  });

  final int id;
  final int accommodationId;
  final String name;
  final double monthlyRent;
  final double? deposit;
  final int? sizeSqm;
  final bool furnished;
  final bool hasPrivateBathroom;
  final List<String> images;
  final String status; // available, reserved, occupied
  final DateTime? availableFrom;

  bool get isAvailable => status == 'available';

  factory Room.fromJson(Map<String, dynamic> json) {
    return Room(
      id: json['id'] as int,
      accommodationId: json['accommodationId'] as int,
      name: json['name'] as String,
      monthlyRent: double.tryParse('${json['monthlyRent']}') ?? 0,
      deposit: json['deposit'] == null
          ? null
          : double.tryParse('${json['deposit']}'),
      sizeSqm: json['sizeSqm'] as int?,
      furnished: json['furnished'] as bool? ?? false,
      hasPrivateBathroom: json['hasPrivateBathroom'] as bool? ?? false,
      images: List<String>.from(json['images'] ?? const []),
      status: json['status'] as String? ?? 'available',
      availableFrom: DateTime.tryParse('${json['availableFrom'] ?? ''}'),
    );
  }
}
