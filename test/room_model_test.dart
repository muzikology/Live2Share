import 'package:flutter_test/flutter_test.dart';
import 'package:live2share/core/models/room.dart';

void main() {
  test('Room.fromJson parses decimal strings and defaults', () {
    final room = Room.fromJson({
      'id': 1,
      'accommodationId': 2,
      'name': 'Room A',
      'monthlyRent': '3500.00',
      'deposit': null,
      'images': null,
    });
    expect(room.monthlyRent, 3500);
    expect(room.deposit, isNull);
    expect(room.images, isEmpty);
    expect(room.isAvailable, isTrue);
  });

  test('reserved room is not available', () {
    final room = Room.fromJson({
      'id': 1,
      'accommodationId': 2,
      'name': 'B',
      'monthlyRent': 1,
      'status': 'reserved',
    });
    expect(room.isAvailable, isFalse);
  });
}
