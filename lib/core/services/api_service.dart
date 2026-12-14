import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/models/application.dart';
import 'package:live2share/core/models/student_user.dart';

class ApiService {
  // Override at build time with: flutter build <target> --dart-define=API_BASE_URL=https://api.yourdomain.com/api
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:5000/api',
  );

  static Future<List<Accommodation>> getAccommodations({
    String? city,
    String? province,
    String? area,
    String? accommodationType,
    double? minRent,
    double? maxRent,
    int? availableRooms,
    String? university,
    bool roomsOnly = false,
  }) async {
    final uri = Uri.parse('$baseUrl/accommodations/search');
    final queryParams = <String, String>{};
    if (roomsOnly) queryParams['roomsOnly'] = 'true';

    if (city != null && city.isNotEmpty) queryParams['city'] = city;
    if (province != null && province.isNotEmpty) queryParams['province'] = province;
    if (area != null && area.isNotEmpty) queryParams['area'] = area;
    if (accommodationType != null && accommodationType.isNotEmpty) {
      queryParams['accommodationType'] = accommodationType;
    }
    if (minRent != null) queryParams['minRent'] = minRent.toString();
    if (maxRent != null) queryParams['maxRent'] = maxRent.toString();
    if (availableRooms != null) queryParams['minRooms'] = availableRooms.toString();
    if (university != null && university.isNotEmpty) queryParams['university'] = university;

    final finalUri = uri.replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);

    try {
      final response = await http.get(finalUri);

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        // The /search endpoint returns {total: number, results: array}
        final List<dynamic> data = responseData['results'] ?? responseData;
        return data.map((json) => Accommodation.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load accommodations: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to load accommodations: $e');
    }
  }

  static Future<Accommodation> getAccommodation(int id) async {
    final uri = Uri.parse('$baseUrl/accommodations/$id');

    try {
      final response = await http.get(uri);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return Accommodation.fromJson(data);
      } else if (response.statusCode == 404) {
        throw Exception('Accommodation not found');
      } else {
        throw Exception('Failed to load accommodation: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to load accommodation: $e');
    }
  }

  static Future<Accommodation> createAccommodation(Map<String, dynamic> data) async {
    final uri = Uri.parse('$baseUrl/accommodations');

    try {
      // Get auth token from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final response = await http.post(
        uri,
        headers: headers,
        body: json.encode(data),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        final responseData = json.decode(response.body);
        return Accommodation.fromJson(responseData);
      } else {
        final errorData = json.decode(response.body);
        throw Exception(errorData['message'] ?? 'Failed to create accommodation: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to create accommodation: $e');
    }
  }

  static Future<List<StudentUser>> getRoommates(int accommodationId) async {
    final uri = Uri.parse('$baseUrl/accommodations/$accommodationId/roommates');

    try {
      final response = await http.get(uri);

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((json) => StudentUser.fromJson(json['user'])).toList();
      } else {
        throw Exception('Failed to load roommates: ${response.statusCode}');
      }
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
  }) async {
    final uri = Uri.parse('$baseUrl/applications');

    final body = json.encode({
      'accommodationId': accommodationId,
      'applicantId': applicantId,
      'message': message,
      'preferredMoveInDate': preferredMoveInDate.toIso8601String(),
      'budgetRange': budgetRange,
      'status': 'pending',
    });

    try {
      final response = await http.post(
        uri,
        headers: await _authHeaders(),
        body: body,
      );

      if (response.statusCode == 201) {
        final data = json.decode(response.body);
        return Application.fromJson(data);
      } else {
        throw Exception('Failed to create application: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to create application: $e');
    }
  }

  static Future<List<Application>> getApplicationsForAccommodation(int accommodationId) async {
    final uri = Uri.parse('$baseUrl/accommodations/$accommodationId/applications');

    try {
      final response = await http.get(uri, headers: await _authHeaders());

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((json) => Application.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load applications: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to load applications: $e');
    }
  }

  static Future<Map<String, dynamic>> getTenantPreferences() async {
    final uri = Uri.parse('$baseUrl/users/me/preferences');
    final headers = await _authHeaders();

    try {
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to manage tenant preferences');
      }
      if (response.statusCode == 404) {
        return <String, dynamic>{};
      }
      throw Exception('Failed to fetch tenant preferences: ${response.statusCode}');
    } catch (e) {
      throw Exception('Failed to fetch tenant preferences: $e');
    }
  }

  static Future<Map<String, dynamic>> saveTenantPreferences(Map<String, dynamic> data) async {
    final uri = Uri.parse('$baseUrl/users/me/preferences');
    final headers = await _authHeaders();

    try {
      final response = await http.put(
        uri,
        headers: headers,
        body: json.encode(data),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = json.decode(response.body);
        return decoded is Map<String, dynamic> ? decoded : data;
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to save tenant preferences');
      }
      final errorData = json.decode(response.body);
      throw Exception(errorData['message'] ?? 'Failed to save tenant preferences');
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
    final uri = Uri.parse('$baseUrl/accommodations/matches');
    final queryParams = <String, String>{};

    if (city != null && city.isNotEmpty) queryParams['city'] = city;
    if (suburbs != null && suburbs.isNotEmpty) queryParams['suburbs'] = suburbs;
    if (maxBudget != null) queryParams['maxBudget'] = maxBudget.toString();
    if (minBedrooms != null) queryParams['bedrooms'] = minBedrooms.toString();
    if (needsParking != null) queryParams['needsParking'] = needsParking.toString();
    if (fibreRequired != null) queryParams['fibreRequired'] = fibreRequired.toString();
    if (furnishedRequired != null) queryParams['furnishedRequired'] = furnishedRequired.toString();
    if (pets != null) queryParams['pets'] = pets.toString();

    try {
      final response = await http.get(
        uri.replace(queryParameters: queryParams.isNotEmpty ? queryParams : null),
        headers: await _authHeaders(),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final matches = (data['matches'] as List?) ?? const <dynamic>[];
        return matches
            .map((match) => AccommodationMatch.fromJson(match as Map<String, dynamic>))
            .toList();
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to view property matches');
      }
      final errorData = json.decode(response.body);
      throw Exception(errorData['message'] ?? 'Failed to load property matches');
    } catch (e) {
      throw Exception('Failed to load property matches: $e');
    }
  }

  static Future<List<Accommodation>> getMyListings() async {
    final uri = Uri.parse('$baseUrl/accommodations/my-listings');
    final headers = await _authHeaders();

    try {
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final List<dynamic> data = body is List ? body : body['results'] ?? body['listings'] ?? [];
        return data.map((item) => Accommodation.fromJson(item)).toList();
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to view your listings');
      }
      final errorData = json.decode(response.body);
      throw Exception(errorData['message'] ?? 'Failed to load your listings');
    } catch (e) {
      throw Exception('Failed to load your listings: $e');
    }
  }

  static Future<String> uploadAccommodationImage({
    required int accommodationId,
    required List<int> bytes,
    required String filename,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/accommodations/$accommodationId/images'),
    )..files.add(http.MultipartFile.fromBytes('image', bytes, filename: filename));
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    final response = await http.Response.fromStream(await request.send());
    final decoded = response.body.isNotEmpty ? json.decode(response.body) : null;

    if (response.statusCode == 201 && decoded is Map<String, dynamic>) {
      return decoded['url'] as String;
    }
    final message = decoded is Map<String, dynamic> ? decoded['message'] : null;
    throw Exception(message ?? 'Failed to upload image: ${response.statusCode}');
  }

  static Future<List<TenantMatch>> getTenantMatches(int accommodationId) async {
    final uri = Uri.parse('$baseUrl/accommodations/$accommodationId/tenant-matches');
    final headers = await _authHeaders();

    try {
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final matches = (data['matches'] as List?) ?? const <dynamic>[];
        return matches
            .map((match) => TenantMatch.fromJson(match as Map<String, dynamic>))
            .toList();
      }
      if (response.statusCode == 401) {
        throw Exception('Please log in to view tenant matches');
      }
      if (response.statusCode == 403) {
        throw Exception('You do not have access to this listing\'s tenant matches');
      }
      final errorData = json.decode(response.body);
      throw Exception(errorData['message'] ?? 'Failed to load tenant matches');
    } catch (e) {
      throw Exception('Failed to load tenant matches: $e');
    }
  }

  static Future<Map<String, String>> _authHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');

    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }
}
