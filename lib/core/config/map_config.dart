import 'package:flutter/foundation.dart';

/// Map tile configuration, supplied with `--dart-define`:
///
///   MAP_TILE_URL_TEMPLATE   e.g. https://api.maptiler.com/maps/streets-v2/256/{z}/{x}/{y}.png?key=YOUR_KEY
///   MAP_TILE_ATTRIBUTION    text shown on the map, e.g. "© MapTiler © OpenStreetMap contributors"
///
/// Use a commercial or self-hosted tile provider in production. The public
/// tile.openstreetmap.org servers are only used as a fallback in debug builds.
class MapConfig {
  const MapConfig({required this.tileUrlTemplate, required this.attribution});

  final String? tileUrlTemplate;
  final String attribution;

  bool get isAvailable => tileUrlTemplate != null;

  static const _template = String.fromEnvironment('MAP_TILE_URL_TEMPLATE');
  static const _attribution = String.fromEnvironment('MAP_TILE_ATTRIBUTION');

  static const _debugTiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static MapConfig get current => resolve(
        template: _template,
        attribution: _attribution,
        isRelease: kReleaseMode,
      );

  @visibleForTesting
  static MapConfig resolve({
    required String template,
    required String attribution,
    required bool isRelease,
  }) {
    if (template.isNotEmpty) {
      return MapConfig(
        tileUrlTemplate: template,
        attribution:
            attribution.isNotEmpty ? attribution : '© OpenStreetMap contributors',
      );
    }
    if (isRelease) {
      return const MapConfig(tileUrlTemplate: null, attribution: '');
    }
    return const MapConfig(
      tileUrlTemplate: _debugTiles,
      attribution: '© OpenStreetMap contributors (development only)',
    );
  }
}
