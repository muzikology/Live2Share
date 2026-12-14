import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:live2share/core/config/map_config.dart';
import 'package:live2share/core/models/accommodation.dart';

/// Marker map over a list of listings. It only displays what it is given, so the list
/// remains the source of truth and the page keeps working if tiles cannot be loaded.
class ListingsMap extends StatefulWidget {
  const ListingsMap({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onSearchArea,
    this.config,
  });

  final List<Accommodation> items;
  final ValueChanged<Accommodation> onOpen;

  /// Called with the visible area when the user asks to search it.
  final void Function(LatLngBounds bounds) onSearchArea;
  final MapConfig? config;

  @override
  State<ListingsMap> createState() => _ListingsMapState();
}

class _ListingsMapState extends State<ListingsMap> {
  static const _southAfrica = LatLng(-28.5, 24.7);
  static const _tileFailureLimit = 6;

  final _controller = MapController();
  Accommodation? _selected;
  int _tileFailures = 0;

  List<Accommodation> get _located =>
      widget.items.where((a) => a.hasLocation).toList();

  MapConfig get _config => widget.config ?? MapConfig.current;

  @override
  Widget build(BuildContext context) {
    final config = _config;
    if (!config.isAvailable) {
      return const _MapNotice(
        icon: Icons.map_outlined,
        message: 'The map is not available in this build. Use the list view to browse places.',
      );
    }

    final located = _located;
    final missing = widget.items.length - located.length;
    final center = located.isEmpty
        ? _southAfrica
        : LatLng(located.first.latitude!, located.first.longitude!);

    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: center,
            initialZoom: located.isEmpty ? 5 : 11,
            minZoom: 3,
            maxZoom: 18,
            onTap: (_, __) => setState(() => _selected = null),
          ),
          children: [
            TileLayer(
              urlTemplate: config.tileUrlTemplate!,
              userAgentPackageName: 'com.live2share.app',
              errorTileCallback: (_, __, ___) {
                if (!mounted) return;
                // Only rebuild once, when the limit is first crossed.
                if (++_tileFailures == _tileFailureLimit) setState(() {});
              },
            ),
            MarkerLayer(
              markers: [
                for (final item in located)
                  Marker(
                    point: LatLng(item.latitude!, item.longitude!),
                    width: 44,
                    height: 44,
                    child: GestureDetector(
                      onTap: () => setState(() => _selected = item),
                      child: Icon(
                        Icons.location_on,
                        size: 40,
                        color: item.id == _selected?.id
                            ? Colors.orange
                            : Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            RichAttributionWidget(
              attributions: [
                if (config.attribution.isNotEmpty) TextSourceAttribution(config.attribution),
              ],
            ),
          ],
        ),
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Center(
            child: FilledButton.tonalIcon(
              onPressed: () => widget.onSearchArea(_controller.camera.visibleBounds),
              icon: const Icon(Icons.search),
              label: const Text('Search this area'),
            ),
          ),
        ),
        if (_tileFailures >= _tileFailureLimit)
          const Positioned(
            top: 56,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: Text('Map tiles could not be loaded. Markers still work, or switch to the list.'),
              ),
            ),
          ),
        if (located.isEmpty || missing > 0)
          Positioned(
            left: 16,
            right: 16,
            bottom: _selected == null ? 16 : 120,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(located.isEmpty
                    ? 'None of these places have a map location yet. Use the list view.'
                    : '$missing place${missing == 1 ? '' : 's'} without a map location only appear in the list.'),
              ),
            ),
          ),
        if (_selected != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Card(
              child: ListTile(
                onTap: () => widget.onOpen(_selected!),
                title: Text(_selected!.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${_selected!.area}, ${_selected!.city} · R ${(_selected!.isForSale ? _selected!.salePrice ?? 0 : _selected!.monthlyRent).toStringAsFixed(0)}',
                ),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
          ),
      ],
    );
  }
}

class _MapNotice extends StatelessWidget {
  const _MapNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Colors.grey),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}
