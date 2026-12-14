import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live2share/core/config/app_config.dart';

String _resolve({
  String override = '',
  bool isRelease = false,
  bool isWeb = false,
  TargetPlatform platform = TargetPlatform.windows,
}) =>
    AppConfig.resolveApiBaseUrl(
      override: override,
      isRelease: isRelease,
      isWeb: isWeb,
      platform: platform,
    );

void main() {
  test('debug defaults are platform aware', () {
    expect(_resolve(), 'http://localhost:5000/api');
    expect(_resolve(platform: TargetPlatform.android),
        'http://10.0.2.2:5000/api');
  });

  test('explicit URL wins in debug', () {
    expect(_resolve(override: 'http://192.168.0.2:5000/api'),
        'http://192.168.0.2:5000/api');
  });

  test('release builds require an https URL', () {
    expect(() => _resolve(isRelease: true), throwsStateError);
    expect(() => _resolve(isRelease: true, override: 'http://x.test/api'),
        throwsStateError);
    expect(_resolve(isRelease: true, override: 'https://x.test/api'),
        'https://x.test/api');
  });
}
