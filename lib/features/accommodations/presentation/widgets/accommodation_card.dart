import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/models/room.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/storage/token_store.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import 'available_rooms_section.dart';

final _rand =
    NumberFormat.currency(locale: 'en_ZA', symbol: 'R', decimalDigits: 0);

final savedListingsProvider = FutureProvider.autoDispose<List<Accommodation>>(
  (ref) => ListingsApi.getSavedListings(),
);

class AccommodationCard extends StatelessWidget {
  const AccommodationCard(
      {super.key,
      required this.accommodation,
      required this.onTap,
      this.roomsOnly = false});

  final Accommodation accommodation;
  final VoidCallback onTap;
  final bool roomsOnly;

  @override
  Widget build(BuildContext context) => roomsOnly
      ? Consumer(
          builder: (context, ref, child) => _buildCard(context,
              ref.watch(availableRoomsProvider(accommodation.id)).valueOrNull))
      : _buildCard(context, null);

  Widget _buildCard(BuildContext context, List<Room>? rooms) {
    final theme = Theme.of(context);
    final item = accommodation;
    final room = rooms == null || rooms.isEmpty
        ? null
        : rooms.reduce((a, b) => a.monthlyRent <= b.monthlyRent ? a : b);
    final price = roomsOnly
        ? room?.monthlyRent
        : item.isForSale
            ? item.salePrice
            : item.monthlyRent;
    final priceLabel = price == null
        ? roomsOnly
            ? 'View room details'
            : 'Price on request'
        : roomsOnly
            ? 'From ${_rand.format(price)} / room / month'
            : '${_rand.format(price)}${item.isForSale ? '' : ' / month'}';
    final images = roomsOnly ? room?.images ?? const <String>[] : item.images;
    final label = roomsOnly
        ? 'ROOMS IN A SHARED HOME'
        : item.isForSale
            ? 'for sale'
            : item.isShared
                ? 'Shared accommodation'
                : 'Property to rent';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 1.8,
            child: Stack(fit: StackFit.expand, children: [
              MarketPhoto(
                  url: images.firstOrNull,
                  icon:
                      roomsOnly ? Icons.bed_outlined : Icons.apartment_rounded),
              if (!roomsOnly && TokenStore.instance.hasToken)
                Positioned(
                    top: 8, right: 8, child: ListingSaveButton(id: item.id)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary, letterSpacing: 0.9)),
              const SizedBox(height: 4),
              Text(item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge),
              Text([item.area, item.city].where((s) => s.isNotEmpty).join(', '),
                  style: theme.textTheme.bodySmall),
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 4, children: [
                Text(item.accommodationType.displayName,
                    style: theme.textTheme.bodySmall),
                if (roomsOnly)
                  Text('${item.availableRooms} available',
                      style: theme.textTheme.bodySmall)
                else ...[
                  Text('${item.totalRooms} rooms',
                      style: theme.textTheme.bodySmall),
                  Text('${item.bathrooms} baths',
                      style: theme.textTheme.bodySmall),
                  if (item.furnished == true)
                    Text('Furnished', style: theme.textTheme.bodySmall),
                ],
                if (room != null && room.furnished)
                  Text('Furnished', style: theme.textTheme.bodySmall),
                if (room != null && room.hasPrivateBathroom)
                  Text('Private bathroom', style: theme.textTheme.bodySmall),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child:
                        Text(priceLabel, style: theme.textTheme.titleMedium)),
                const Icon(Icons.arrow_forward_rounded, size: 20),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class ListingSaveButton extends ConsumerStatefulWidget {
  const ListingSaveButton({super.key, required this.id});
  final int id;

  @override
  ConsumerState<ListingSaveButton> createState() => _ListingSaveButtonState();
}

class _ListingSaveButtonState extends ConsumerState<ListingSaveButton> {
  bool _busy = false;
  bool? _localSaved;

  Future<void> _toggle() async {
    setState(() => _busy = true);
    try {
      final saved = await ListingsApi.toggleSavedListing(widget.id);
      if (!mounted) return;
      setState(() => _localSaved = saved);
      ref.invalidate(savedListingsProvider);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not update saved properties. Try again.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final server = ref.watch(savedListingsProvider);
    ref.listen(savedListingsProvider, (previous, next) {
      if (_localSaved != null && next is AsyncData) {
        setState(() => _localSaved = null);
      }
    });
    final saved = _localSaved ??
        server.valueOrNull?.any((item) => item.id == widget.id) ??
        false;
    return IconButton.filledTonal(
      tooltip: saved ? 'Remove from saved properties' : 'Save property',
      onPressed: _busy || server.isLoading ? null : _toggle,
      style: IconButton.styleFrom(
          backgroundColor: scheme.surface,
          foregroundColor: saved ? scheme.error : scheme.onSurface),
      icon: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        child: Icon(
            saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            key: ValueKey(saved)),
      ),
    );
  }
}
