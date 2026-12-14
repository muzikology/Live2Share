import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/models/landlord_summary.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';

class LandlordDashboardPage extends StatefulWidget {
  const LandlordDashboardPage({super.key});

  @override
  State<LandlordDashboardPage> createState() => _LandlordDashboardPageState();
}

class _LandlordDashboardPageState extends State<LandlordDashboardPage> {
  bool _isLoading = true;
  String? _errorMessage;
  List<Accommodation> _listings = [];
  LandlordSummary? _summary;

  @override
  void initState() {
    super.initState();
    _loadListings();
  }

  Future<void> _loadListings() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final listings = await ListingsApi.getMyListings();
      // The summary is supplementary; the dashboard still works without it.
      final summary = await ListingsApi.getLandlordSummary()
          .then<LandlordSummary?>((s) => s)
          .catchError((_) => null);
      if (!mounted) return;
      setState(() {
        _listings = listings;
        _summary = summary;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Widget _buildSummary(BuildContext context) {
    final summary = _summary;
    if (summary == null) return const SizedBox.shrink();
    Widget tile(String label, int value, IconData icon) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Icon(icon),
                  const SizedBox(height: 4),
                  Text('$value', style: Theme.of(context).textTheme.titleLarge),
                  Text(label,
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const MarketHeading(
          kicker: 'PROPERTY WORKSPACE',
          title: 'Portfolio overview',
          detail: 'Manage your properties and keep track of tenant activity.'),
      const SizedBox(height: 12),
      Row(children: [
        tile('Listings', summary.listings, Icons.home_work_outlined),
        const SizedBox(width: 8),
        tile('Pending', summary.pendingApplications, Icons.hourglass_top),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        tile('Approved', summary.approvedApplications,
            Icons.check_circle_outline),
        const SizedBox(width: 8),
        tile('Views', summary.views, Icons.visibility_outlined),
      ]),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => context.push('/messages'),
        icon: const Icon(Icons.mail_outline),
        label: const Text('Open enquiries inbox'),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Landlord dashboard'),
        actions: [
          IconButton(
            onPressed: () => context.go('/list-accommodation'),
            icon: const Icon(Icons.add_home),
            tooltip: 'Add listing',
          ),
        ],
      ),
      body: MarketWidth(
        maxWidth: 900,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline,
                              size: 56, color: Colors.red),
                          const SizedBox(height: 16),
                          Text(
                            'Unable to load your listings',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _loadListings,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadListings,
                    child: _listings.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.home_work_outlined,
                                      size: 60, color: Colors.grey),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'No listings yet',
                                    style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Add a property to start receiving tenant enquiries.',
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 20),
                                  ElevatedButton.icon(
                                    onPressed: () =>
                                        context.go('/list-accommodation'),
                                    icon: const Icon(Icons.add),
                                    label: const Text('Create listing'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _listings.length + 1,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              if (index == 0) return _buildSummary(context);
                              final accommodation = _listings[index - 1];
                              final stats =
                                  _summary?.byListing[accommodation.id];
                              final pending = stats?.pendingApplications ?? 0;
                              return Card(
                                child: ListTile(
                                  onTap: () => context
                                      .go('/accommodation/${accommodation.id}'),
                                  contentPadding: const EdgeInsets.all(16),
                                  title: Text(
                                    accommodation.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Chip(
                                            label: Text(
                                                stats?.isSuspended == true
                                                    ? 'Suspended'
                                                    : stats?.listingStatus ==
                                                            'DRAFT'
                                                        ? 'Draft'
                                                        : accommodation.isActive
                                                            ? 'Active'
                                                            : 'Inactive')),
                                        Text(
                                            '${accommodation.area}, ${accommodation.city}'),
                                        const SizedBox(height: 4),
                                        Text(accommodation.isForSale
                                            ? 'R ${accommodation.salePrice?.toStringAsFixed(0) ?? '-'} for sale'
                                            : 'R ${accommodation.monthlyRent.toStringAsFixed(0)} / month'),
                                        const SizedBox(height: 4),
                                        Text(stats == null
                                            ? '${accommodation.availableRooms} rooms available'
                                            : '${stats.availableRooms} available · ${stats.reservedRooms} reserved · ${stats.occupiedRooms} occupied · ${stats.views} views'),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: () => context.go(
                                                '/landlord/applications/${accommodation.id}',
                                              ),
                                              icon: const Icon(
                                                  Icons.assignment_outlined,
                                                  size: 18),
                                              label: Text(pending > 0
                                                  ? 'Applications ($pending pending)'
                                                  : 'Applications'),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => context.go(
                                                '/landlord/rooms/${accommodation.id}',
                                              ),
                                              icon: const Icon(
                                                  Icons.bed_outlined,
                                                  size: 18),
                                              label: const Text('Rooms'),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => context.go(
                                                '/landlord/tenant-matches/${accommodation.id}',
                                              ),
                                              icon: const Icon(
                                                  Icons.people_outline,
                                                  size: 18),
                                              label: const Text(
                                                  'Matching tenants'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          )),
      ),
    );
  }
}
