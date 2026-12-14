import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:live2share/core/models/room.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';

final availableRoomsProvider = FutureProvider.autoDispose
    .family<List<Room>, int>((ref, id) async => (await ListingsApi.getRooms(id))
        .where((room) => room.isAvailable)
        .toList());

class AvailableRoomsSection extends ConsumerWidget {
  const AvailableRoomsSection({super.key, required this.accommodationId});

  final int accommodationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = availableRoomsProvider(accommodationId);
    final theme = Theme.of(context);
    final rand =
        NumberFormat.currency(locale: 'en_ZA', symbol: 'R', decimalDigits: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MarketHeading(
            title: 'Available rooms',
            detail: 'These prices are for one room, not the whole property.'),
        const SizedBox(height: 12),
        ref.watch(provider).when(
              loading: () => const MarketSkeleton(),
              error: (error, stack) => MarketState(
                icon: Icons.cloud_off_outlined,
                title: 'Rooms unavailable',
                detail: 'You can try loading room details again.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(provider),
              ),
              data: (rooms) => rooms.isEmpty
                  ? const Text(
                      'No individual rooms are currently listed for this property.')
                  : Column(
                      children: [
                        for (final room in rooms)
                          Card(
                            clipBehavior: Clip.antiAlias,
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (room.images.isNotEmpty)
                                  SizedBox(
                                    height: 160,
                                    child: PageView(
                                      children: [
                                        for (final url in room.images)
                                          MarketPhoto(
                                              url: url,
                                              icon: Icons.bed_outlined)
                                      ],
                                    ),
                                  ),
                                ListTile(
                                  title: Text(room.name,
                                      style: theme.textTheme.titleMedium),
                                  subtitle: Text([
                                    '${rand.format(room.monthlyRent)} / room / month',
                                    if (room.furnished) 'Furnished',
                                    if (room.hasPrivateBathroom)
                                      'Private bathroom',
                                    if (room.availableFrom != null)
                                      'Available from ${DateFormat.yMMMd().format(room.availableFrom!)}',
                                  ].join(' · ')),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
      ],
    );
  }
}
