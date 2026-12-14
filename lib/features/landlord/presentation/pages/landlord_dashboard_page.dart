import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/services/listings_api.dart';

class LandlordDashboardPage extends StatefulWidget {
  const LandlordDashboardPage({super.key});

  @override
  State<LandlordDashboardPage> createState() => _LandlordDashboardPageState();
}

class _LandlordDashboardPageState extends State<LandlordDashboardPage> {
  bool _isLoading = true;
  String? _errorMessage;
  List<Accommodation> _listings = [];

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
      if (!mounted) return;
      setState(() {
        _listings = listings;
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 56, color: Colors.red),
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
                                const Icon(Icons.home_work_outlined, size: 60, color: Colors.grey),
                                const SizedBox(height: 16),
                                const Text(
                                  'No listings yet',
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Add a property to start receiving tenant enquiries.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 20),
                                ElevatedButton.icon(
                                  onPressed: () => context.go('/list-accommodation'),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Create listing'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _listings.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final accommodation = _listings[index];
                            return Card(
                              child: ListTile(
                                onTap: () => context.go('/accommodation/${accommodation.id}'),
                                contentPadding: const EdgeInsets.all(16),
                                title: Text(
                                  accommodation.title,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('${accommodation.area}, ${accommodation.city}'),
                                      const SizedBox(height: 4),
                                      Text('R ${accommodation.monthlyRent.toStringAsFixed(0)} / month'),
                                      const SizedBox(height: 4),
                                      Text('${accommodation.availableRooms} rooms available'),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          OutlinedButton.icon(
                                            onPressed: () => context.go(
                                              '/landlord/applications/${accommodation.id}',
                                            ),
                                            icon: const Icon(Icons.assignment_outlined, size: 18),
                                            label: const Text('Applications'),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () => context.go(
                                              '/landlord/rooms/${accommodation.id}',
                                            ),
                                            icon: const Icon(Icons.bed_outlined, size: 18),
                                            label: const Text('Rooms'),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () => context.go(
                                              '/landlord/tenant-matches/${accommodation.id}',
                                            ),
                                            icon: const Icon(Icons.people_outline, size: 18),
                                            label: const Text('Matching tenants'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                trailing: Chip(
                                  label: Text(accommodation.isActive ? 'Active' : 'Draft'),
                                  backgroundColor: accommodation.isActive
                                      ? Colors.green[100]
                                      : Colors.orange[100],
                                ),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
