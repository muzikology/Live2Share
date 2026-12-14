import 'package:dio/dio.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/models/application.dart';
import 'package:live2share/core/models/landlord_summary.dart';
import 'package:live2share/core/models/room.dart';
import 'package:live2share/core/models/student_user.dart';
import 'package:live2share/core/services/dio_api_service.dart' as dio_api;

class AccommodationPage {
  const AccommodationPage({required this.items, required this.total});

  final List<Accommodation> items;
  final int total;
}

/// Listing, application and preference calls used by the property features.
/// Runs on the shared Dio client, so base URL, auth header, timeouts and 401 handling
/// are the same as everywhere else in the app.
class ListingsApi {
  ListingsApi._();

  static Dio get _dio => dio_api.ApiService.shared.dio;

  // Non-2xx responses are returned (not thrown) so each call can map status codes itself.
  static Future<Response<dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? data,
    String? contentType,
  }) {
    return _dio.request<dynamic>(
      path,
      queryParameters: query,
      data: data,
      options: Options(
        method: method,
        contentType: contentType,
        validateStatus: (_) => true,
      ),
    );
  }

  static String _message(Response<dynamic> r, String fallback) {
    final body = r.data;
    if (body is Map && body['message'] is String) {
      return body['message'] as String;
    }
    return fallback;
  }

  static bool _ok(Response<dynamic> r) =>
      r.statusCode != null && r.statusCode! >= 200 && r.statusCode! < 300;

  static Map<String, dynamic> _query(Map<String, Object?> raw) {
    final out = <String, dynamic>{};
    raw.forEach((key, value) {
      if (value == null) return;
      if (value is String && value.isEmpty) return;
      out[key] = value.toString();
    });
    return out;
  }

  static Future<AccommodationPage> getAccommodations({
    String? city,
    String? province,
    String? area,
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
    try {
      final response = await _send('GET', '/accommodations/search',
          query: _query({
            'roomsOnly': roomsOnly ? 'true' : null,
            'bbox': bbox,
            'sortBy': sortBy,
            'city': city,
            'province': province,
            'area': area,
            'accommodationType': accommodationType,
            'minRent': minRent,
            'maxRent': maxRent,
            'minRooms': availableRooms,
            'university': university,
            'listingType': listingType,
            'limit': limit,
            'offset': offset,
          }));
      if (!_ok(response)) {
        throw Exception(
            'Failed to load accommodations: ${response.statusCode}');
      }
      final body = response.data;
      // The /search endpoint returns {total, results}.
      final List<dynamic> data =
          body is Map ? (body['results'] ?? const []) : body;
      final items = data.map((j) => Accommodation.fromJson(j)).toList();
      final total = body is Map && body['total'] is int
          ? body['total'] as int
          : items.length;
      return AccommodationPage(items: items, total: total);
    } catch (e) {
      throw Exception('Failed to load accommodations: $e');
    }
  }

  static Future<Accommodation> getAccommodation(int id) async {
    try {
      final response = await _send('GET', '/accommodations/$id');
      if (_ok(response)) return Accommodation.fromJson(response.data);
      if (response.statusCode == 404) {
        throw Exception('Accommodation not found');
      }
      throw Exception('Failed to load accommodation: ${response.statusCode}');
    } catch (e) {
      throw Exception('Failed to load accommodation: $e');
    }
  }

  static Future<List<Accommodation>> getSavedListings() async {
    final response = await _send('GET', '/accommodations/user/favorites');
    if (!_ok(response)) {
      throw Exception(_message(response, 'Could not load saved properties'));
    }
    return (response.data as List)
        .map((item) => Accommodation.fromJson(item))
        .toList();
  }

  static Future<bool> toggleSavedListing(int id) async {
    final response = await _send('POST', '/accommodations/$id/favorite');
    if (!_ok(response)) {
      throw Exception(_message(response, 'Could not change saved property'));
    }
    return (response.data as Map)['isFavorite'] == true;
  }

  static Future<Accommodation> createAccommodation(
      Map<String, dynamic> data) async {
    try {
      final response = await _send('POST', '/accommodations', data: data);
      if (_ok(response)) return Accommodation.fromJson(response.data);
      throw Exception(_message(
          response, 'Failed to create accommodation: ${response.statusCode}'));
    } catch (e) {
      throw Exception('Failed to create accommodation: $e');
    }
  }

  static Future<List<StudentUser>> getRoommates(int accommodationId) async {
    try {
      final response =
          await _send('GET', '/accommodations/$accommodationId/roommates');
      if (!_ok(response)) {
        throw Exception('Failed to load roommates: ${response.statusCode}');
      }
      final List<dynamic> data = response.data;
      return data.map((j) => StudentUser.fromJson(j['user'])).toList();
    } catch (e) {
      throw Exception('Failed to load roommates: $e');
    }
  }

  static Future<Application> createApplication({
    required int accommodationId,
    required int applicantId,
    required String message,
    required DateTime preferredMoveInDate,
    required String budgetRange,
    int? roomId,
  }) async {
    try {
      final response = await _send('POST', '/applications', data: {
        'accommodationId': accommodationId,
        'applicantId': applicantId,
        'message': message,
        'preferredMoveInDate': preferredMoveInDate.toIso8601String(),
        'budgetRange': budgetRange,
        'status': 'pending',
        if (roomId != null) 'roomId': roomId,
      });
      if (response.statusCode == 201) {
        return Application.fromJson(response.data);
      }
      throw Exception(_message(
          response, 'Failed to create application: ${response.statusCode}'));
    } catch (e) {
      throw Exception('Failed to create application: $e');
    }
  }

  static Future<void> reportListing(int listingId, String reason,
      {String? details}) async {
    final response = await _send('POST', '/reports', data: {
      'targetType': 'listing',
      'targetId': listingId,
      'reason': reason,
      if (details != null) 'details': details,
    });
    if (response.statusCode == 201) return;
    throw Exception(
        _message(response, 'Failed to submit report: ${response.statusCode}'));
  }

  static Future<void> blockUser(int userId) async {
    final response = await _send('POST', '/blocks', data: {'userId': userId});
    if (response.statusCode == 201) return;
    throw Exception(
        _message(response, 'Failed to block user: ${response.statusCode}'));
  }

  static Future<LandlordSummary> getLandlordSummary() async {
    final response = await _send('GET', '/landlord/summary');
    if (!_ok(response)) {
      throw Exception(
          _message(response, 'Failed to load summary: ${response.statusCode}'));
    }
    return LandlordSummary.fromJson(response.data as Map<String, dynamic>);
  }

  static Future<List<Room>> getRooms(int accommodationId) async {
    final response =
        await _send('GET', '/accommodations/$accommodationId/rooms');
    if (!_ok(response)) {
      throw Exception(
          _message(response, 'Failed to load rooms: ${response.statusCode}'));
    }
    return (response.data as List).map((j) => Room.fromJson(j)).toList();
  }

  static Future<Room> createRoom(
      int accommodationId, Map<String, dynamic> data) async {
    final response = await _send(
        'POST', '/accommodations/$accommodationId/rooms',
        data: data);
    if (response.statusCode == 201) return Room.fromJson(response.data);
    throw Exception(
        _message(response, 'Failed to add room: ${response.statusCode}'));
  }

  static Future<Room> updateRoom(
      int accommodationId, int roomId, Map<String, dynamic> data) async {
    final response = await _send(
        'PUT', '/accommodations/$accommodationId/rooms/$roomId',
        data: data);
    if (_ok(response)) return Room.fromJson(response.data);
    throw Exception(
        _message(response, 'Failed to update room: ${response.statusCode}'));
  }

  static Future<void> deleteRoom(int accommodationId, int roomId) async {
    final response =
        await _send('DELETE', '/accommodations/$accommodationId/rooms/$roomId');
    if (!_ok(response)) {
      throw Exception(
          _message(response, 'Failed to delete room: ${response.statusCode}'));
    }
  }

  static Future<List<Application>> getApplicationsForAccommodation(
      int accommodationId) async {
    try {
      final response =
          await _send('GET', '/accommodations/$accommodationId/applications');
      if (!_ok(response)) {
        throw Exception('Failed to load applications: ${response.statusCode}');
      }
      final List<dynamic> data = response.data;
      return data.map((j) => Application.fromJson(j)).toList();
    } catch (e) {
      throw Exception('Failed to load applications: $e');
    }
  }

  static Future<List<Application>> getMyApplications() async {
    try {
      final response = await _send('GET', '/applications/mine');
      if (!_ok(response)) {
        throw Exception(_message(response, 'Failed to load applications'));
      }
      final List<dynamic> data = response.data;
      return data.map((j) => Application.fromJson(j)).toList();
    } catch (e) {
      throw Exception('Failed to load applications: $e');
    }
  }

  /// [status] is approved, rejected or cancelled; the server enforces who may do what.
  static Future<void> updateApplicationStatus(
    int applicationId,
    String status, {
    String? reason,
  }) async {
    final response =
        await _send('PATCH', '/applications/$applicationId/status', data: {
      'status': status,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
    if (!_ok(response)) {
      throw Exception(_message(response, 'Failed to update application'));
    }
  }

  static Future<Map<String, dynamic>> getTenantPreferences() async {
    try {
      final response = await _send('GET', '/users/me/preferences');
      if (_ok(response)) {
        final body = response.data;
        return body is Map<String, dynamic> ? body : <String, dynamic>{};
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to manage tenant preferences');
      }
      if (response.statusCode == 404) return <String, dynamic>{};
      throw Exception(
          'Failed to fetch tenant preferences: ${response.statusCode}');
    } catch (e) {
      throw Exception('Failed to fetch tenant preferences: $e');
    }
  }

  static Future<Map<String, dynamic>> saveTenantPreferences(
      Map<String, dynamic> data) async {
    try {
      final response = await _send('PUT', '/users/me/preferences', data: data);
      if (_ok(response)) {
        final body = response.data;
        return body is Map<String, dynamic> ? body : data;
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to save tenant preferences');
      }
      throw Exception(_message(response, 'Failed to save tenant preferences'));
    } catch (e) {
      throw Exception('Failed to save tenant preferences: $e');
    }
  }

  static Future<List<AccommodationMatch>> getAccommodationMatches({
    String? city,
    String? suburbs,
    int? maxBudget,
    int? minBedrooms,
    bool? needsParking,
    bool? fibreRequired,
    bool? furnishedRequired,
    bool? pets,
  }) async {
    try {
      final response = await _send('GET', '/accommodations/matches',
          query: _query({
            'city': city,
            'suburbs': suburbs,
            'maxBudget': maxBudget,
            'bedrooms': minBedrooms,
            'needsParking': needsParking,
            'fibreRequired': fibreRequired,
            'furnishedRequired': furnishedRequired,
            'pets': pets,
          }));
      if (_ok(response)) {
        final matches =
            (response.data['matches'] as List?) ?? const <dynamic>[];
        return matches
            .map((m) => AccommodationMatch.fromJson(m as Map<String, dynamic>))
            .toList();
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to view property matches');
      }
      throw Exception(_message(response, 'Failed to load property matches'));
    } catch (e) {
      throw Exception('Failed to load property matches: $e');
    }
  }

  static Future<List<Accommodation>> getMyListings() async {
    try {
      final response = await _send('GET', '/accommodations/my-listings');
      if (_ok(response)) {
        final body = response.data;
        final List<dynamic> data =
            body is List ? body : body['results'] ?? body['listings'] ?? [];
        return data.map((item) => Accommodation.fromJson(item)).toList();
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to view your listings');
      }
      throw Exception(_message(response, 'Failed to load your listings'));
    } catch (e) {
      throw Exception('Failed to load your listings: $e');
    }
  }

  static Future<String> uploadAccommodationImage({
    required int accommodationId,
    required List<int> bytes,
    required String filename,
  }) async {
    final response = await _send(
      'POST',
      '/accommodations/$accommodationId/images',
      data: FormData.fromMap({
        'image': MultipartFile.fromBytes(bytes, filename: filename),
      }),
      contentType: Headers.multipartFormDataContentType,
    );
    final body = response.data;
    if (response.statusCode == 201 && body is Map) return body['url'] as String;
    throw Exception(
        _message(response, 'Failed to upload image: ${response.statusCode}'));
  }

  static Future<List<TenantMatch>> getTenantMatches(int accommodationId) async {
    try {
      final response =
          await _send('GET', '/accommodations/$accommodationId/tenant-matches');
      if (_ok(response)) {
        final matches =
            (response.data['matches'] as List?) ?? const <dynamic>[];
        return matches
            .map((m) => TenantMatch.fromJson(m as Map<String, dynamic>))
            .toList();
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to view tenant matches');
      }
      if (response.statusCode == 403) {
        throw Exception(
            "You do not have access to this listing's tenant matches");
      }
      throw Exception(_message(response, 'Failed to load tenant matches'));
    } catch (e) {
      throw Exception('Failed to load tenant matches: $e');
    }
  }
}
