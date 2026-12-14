import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:live2share/core/storage/token_store.dart';
import 'dart:convert';

class AuthService {
  final Dio _dio;
  static const String _userKey = 'user_data';

  AuthService(this._dio);

  Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
    required String firstName,
    required String lastName,
    required String userType,
    String? phone,
    String? university,
    String? studyField,
    int? yearOfStudy,
  }) async {
    try {
      final response = await _dio.post(
        '/auth/register',
        data: {
          'username': username,
          'email': email,
          'password': password,
          'firstName': firstName,
          'lastName': lastName,
          'userType': userType,
          'phone': phone,
          'university': university,
          'studyField': studyField,
          'yearOfStudy': yearOfStudy,
        },
      );

      final token = response.data['token'] as String?;
      final user = response.data['user'] as Map<String, dynamic>?;

      if (token == null || user == null) {
        throw Exception('Server returned incomplete response data');
      }

      await _saveAuthData(token, user);

      return user;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    try {
      final response = await _dio.post(
        '/auth/login',
        data: {
          'identifier': identifier,
          'password': password,
        },
      );

      final token = response.data['token'] as String?;
      final user = response.data['user'] as Map<String, dynamic>?;

      if (token == null || user == null) {
        throw Exception('Server returned incomplete response data');
      }

      await _saveAuthData(token, user);

      return user;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<void> requestPasswordReset({required String email}) async {
    try {
      await _dio.post(
        '/auth/forgot-password',
        data: {'email': email},
      );
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<void> resetPassword(
      {required String token, required String newPassword}) async {
    try {
      await _dio.post(
        '/auth/reset-password',
        data: {'token': token, 'newPassword': newPassword},
      );
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Requests a new email verification code be sent to the signed-in user's email.
  /// Returns the response data (may include a `code` field in non-production environments).
  Future<Map<String, dynamic>> sendVerificationEmail() async {
    try {
      final response = await _dio.post('/auth/send-verification-email');
      return response.data is Map<String, dynamic>
          ? response.data
          : <String, dynamic>{};
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Verifies the signed-in user's email using the code sent via [sendVerificationEmail].
  Future<void> verifyEmail({required String code}) async {
    try {
      await _dio.post('/auth/verify-email', data: {'code': code});
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
    _dio.options.headers.remove('Authorization');
    await TokenStore.instance.clear();
  }

  Future<String?> getToken() => TokenStore.instance.read();

  Future<Map<String, dynamic>?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userJson = prefs.getString(_userKey);
    if (userJson != null) {
      return json.decode(userJson);
    }

    return null;
  }

  static bool canManageListings(Object? role) =>
      role == 'landlord' || role == 'agent' || role == 'admin';

  Future<bool> isAuthenticated() async {
    final token = await getToken();
    return token != null;
  }

  Future<Map<String, dynamic>> getCurrentUserFromApi() async {
    try {
      final response = await _dio.get('/auth/me');
      final user = response.data;

      // Update stored user data
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, json.encode(user));

      return user;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<void> _saveAuthData(String token, Map<String, dynamic> user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, json.encode(user));
      await TokenStore.instance.save(token);

      // Set token in Dio headers for future requests
      _dio.options.headers['Authorization'] = 'Bearer $token';
    } catch (e) {
      debugPrint('Error saving auth data: $e');
      rethrow;
    }
  }

  String _handleError(DioException e) {
    if (e.response != null) {
      try {
        final data = e.response?.data;
        if (data is Map<String, dynamic>) {
          final message =
              data['message'] ?? data['error'] ?? 'An error occurred';
          return message;
        } else if (data is String) {
          return data;
        } else {
          return 'Server error: ${e.response?.statusCode}';
        }
      } catch (_) {
        return 'Failed to load response data: ${e.response?.statusCode}';
      }
    } else if (e.type == DioExceptionType.connectionTimeout) {
      return 'Connection timeout. Please check your internet connection.';
    } else if (e.type == DioExceptionType.receiveTimeout) {
      return 'Request timeout. Please try again.';
    } else {
      return 'Network error: ${e.message}';
    }
  }
}
