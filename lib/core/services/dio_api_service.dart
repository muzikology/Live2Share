import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:live2share/core/config/app_config.dart';
import 'package:live2share/core/storage/token_store.dart';

class ApiService {
  /// Shared client for code that has no Riverpod context.
  static final ApiService shared = ApiService();

  final Dio dio;

  ApiService({String? baseUrl}) : dio = Dio(
    BaseOptions(
      baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        'Content-Type': 'application/json',
      },
    ),
  ) {
    // Add interceptors for logging, error handling, and auth token
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Automatically add auth token to requests
          final token = await TokenStore.instance.read();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onResponse: (response, handler) async {
          // Requests made with validateStatus: (_) => true never reach onError.
          if (response.statusCode == 401 &&
              response.requestOptions.headers.containsKey('Authorization')) {
            await TokenStore.instance.clear();
          }
          return handler.next(response);
        },
        onError: (error, handler) async {
          // A 401 on an authenticated request means the session expired or was revoked;
          // clearing the token makes the router send the user back to login.
          if (error.response?.statusCode == 401 &&
              error.requestOptions.headers.containsKey('Authorization')) {
            await TokenStore.instance.clear();
          }
          return handler.next(error);
        },
      ),
    );
  }

  // GET request
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    try {
      return await dio.get(path, queryParameters: queryParameters);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // POST request
  Future<Response> post(String path, {dynamic data}) async {
    try {
      return await dio.post(path, data: data);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // PUT request
  Future<Response> put(String path, {dynamic data}) async {
    try {
      return await dio.put(path, data: data);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // DELETE request
  Future<Response> delete(String path) async {
    try {
      return await dio.delete(path);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  // Set authorization token
  void setAuthToken(String token) {
    dio.options.headers['Authorization'] = 'Bearer $token';
  }

  // Remove authorization token
  void clearAuthToken() {
    dio.options.headers.remove('Authorization');
  }

  // Error handler
  String _handleError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timeout. Please check your internet connection.';
      case DioExceptionType.badResponse:
        try {
          final data = error.response?.data;
          if (data is Map<String, dynamic>) {
            return data['message'] ?? 
                   data['error'] ?? 
                   'Server error: ${error.response?.statusCode}';
          } else if (data is String) {
            return data;
          } else {
            return 'Server error: ${error.response?.statusCode}';
          }
        } catch (_) {
          return 'Failed to load response data: ${error.response?.statusCode}';
        }
      case DioExceptionType.cancel:
        return 'Request cancelled';
      case DioExceptionType.connectionError:
        return 'Connection error. Please check your internet connection.';
      default:
        return error.message ?? 'An unexpected error occurred';
    }
  }
}

// Provider for ApiService
final apiServiceProvider = Provider<ApiService>((ref) {
  return ApiService.shared;
});
