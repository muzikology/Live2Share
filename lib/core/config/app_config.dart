import 'package:flutter/foundation.dart';

/// Build-time configuration. Everything is supplied with `--dart-define`:
///
///   flutter run --dart-define=API_BASE_URL=http://192.168.0.10:5000/api
///   flutter build apk --dart-define=API_BASE_URL=https://api.example.com/api --dart-define=APP_ENV=production
class AppConfig {
  AppConfig._();

  static const String _apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// development, staging or production. Informational; behaviour keys off [kReleaseMode].
  static const String environment =
      String.fromEnvironment('APP_ENV', defaultValue: 'development');

  /// Debug/profile builds fall back to the local dev server (the Android emulator reaches
  /// the host machine at 10.0.2.2). Release builds must be given an https URL so a shipped
  /// app can never silently point at localhost or send credentials over plain http.
  static String get apiBaseUrl => resolveApiBaseUrl(
        override: _apiBaseUrl,
        isRelease: kReleaseMode,
        isWeb: kIsWeb,
        platform: defaultTargetPlatform,
      );

  @visibleForTesting
  static String resolveApiBaseUrl({
    required String override,
    required bool isRelease,
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    if (override.isNotEmpty) {
      if (isRelease && !override.startsWith('https://')) {
        throw StateError('API_BASE_URL must use https:// in release builds.');
      }
      return override;
    }
    if (isRelease) {
      throw StateError(
          'API_BASE_URL must be set with --dart-define for release builds.');
    }
    if (!isWeb && platform == TargetPlatform.android) {
      return 'http://10.0.2.2:5000/api';
    }
    return 'http://localhost:5000/api';
  }
}
