import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:live2share/core/models/application.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/features/applications/presentation/widgets/application_status_chip.dart';

/// The signed-in user's own applications, with the option to cancel an active one.
class ApplicationsPage extends StatefulWidget {
  const ApplicationsPage({super.key});

  @override
  State<ApplicationsPage> createState() => _ApplicationsPageState();
}

class _ApplicationsPageState extends State<ApplicationsPage> {
  late Future<List<Application>> _future;
  final Set<int> _busy = {};

  @override
  void initState() {
    super.initState();
    _future = ListingsApi.getMyApplications();
  }

  Future<void> _reload() async {
    final next = ListingsApi.getMyApplications();
    setState(() => _future = next);
    await next.catchError((_) => <Application>[]);
  }

  Future<void> _cancel(Application application) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel application?'),
        content: const Text('The landlord will no longer see this application as active.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel application'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy.add(application.id));
    try {
      await ListingsApi.updateApplicationStatus(application.id, 'cancelled');
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(application.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My applications')),
      body: FutureBuilder<List<Application>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.error.toString().replaceFirst('Exception: ', ''),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _reload, child: const Text('Try again')),
                  ],
                ),
              ),
            );
          }
          final applications = snapshot.data ?? const <Application>[];
          if (applications.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.assignment_outlined, size: 56, color: Colors.grey),
                    const SizedBox(height: 12),
                    const Text('You have not applied to any listings yet.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => context.go('/accommodations'),
                      child: const Text('Browse listings'),
                    ),
                  ],
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: applications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _ApplicationCard(
                application: applications[index],
                busy: _busy.contains(applications[index].id),
                onCancel: () => _cancel(applications[index]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.busy,
    required this.onCancel,
  });

  final Application application;
  final bool busy;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final listing = application.accommodation;
    final canCancel = application.status == ApplicationStatus.pending ||
        application.status == ApplicationStatus.approved;
    final dateFormat = DateFormat.yMMMd();

    return Card(
      child: InkWell(
        onTap: () => context.go('/accommodation/${application.accommodationId}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      listing?.title ?? 'Listing #${application.accommodationId}',
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ApplicationStatusChip(status: application.status),
                ],
              ),
              if (listing != null) ...[
                const SizedBox(height: 4),
                Text('${listing.area}, ${listing.city}  •  R ${listing.monthlyRent.toStringAsFixed(0)} / month'),
              ],
              const SizedBox(height: 8),
              Text('Applied ${dateFormat.format(application.createdAt.toLocal())}'
                  '  •  Move-in ${dateFormat.format(application.preferredMoveInDate.toLocal())}'),
              if (application.status == ApplicationStatus.approved) ...[
                const SizedBox(height: 8),
                const Text(
                  'Approved. Open the listing to see the full address.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
              if (application.status == ApplicationStatus.rejected &&
                  (application.rejectionReason ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Reason: ${application.rejectionReason}'),
              ],
              if (canCancel) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: busy ? null : onCancel,
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Cancel application'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
