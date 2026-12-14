import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:live2share/core/models/application.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/features/applications/presentation/widgets/application_status_chip.dart';

/// Landlord view: applications for one of their listings, with approve / reject.
class ListingApplicationsPage extends StatefulWidget {
  const ListingApplicationsPage({super.key, required this.accommodationId});

  final int accommodationId;

  @override
  State<ListingApplicationsPage> createState() => _ListingApplicationsPageState();
}

class _ListingApplicationsPageState extends State<ListingApplicationsPage> {
  late Future<List<Application>> _future;
  final Set<int> _busy = {};

  @override
  void initState() {
    super.initState();
    _future = ListingsApi.getApplicationsForAccommodation(widget.accommodationId);
  }

  Future<void> _reload() async {
    final next = ListingsApi.getApplicationsForAccommodation(widget.accommodationId);
    setState(() => _future = next);
    await next.catchError((_) => <Application>[]);
  }

  Future<void> _decide(Application application, String status) async {
    String? reason;
    if (status == 'rejected') {
      final controller = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Reject application'),
          content: TextField(
            controller: controller,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Reason (optional, shown to the applicant)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      reason = controller.text.trim();
      controller.dispose();
      if (confirmed != true) return;
    }

    setState(() => _busy.add(application.id));
    try {
      await ListingsApi.updateApplicationStatus(application.id, status, reason: reason);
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
      appBar: AppBar(title: const Text('Applications')),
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
            return const Center(child: Text('No applications for this listing yet.'));
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: applications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final application = applications[index];
                return _ListingApplicationCard(
                  application: application,
                  busy: _busy.contains(application.id),
                  onApprove: () => _decide(application, 'approved'),
                  onReject: () => _decide(application, 'rejected'),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _ListingApplicationCard extends StatelessWidget {
  const _ListingApplicationCard({
    required this.application,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final Application application;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final applicant = application.applicant;
    final name = applicant == null
        ? 'Applicant #${application.applicantId}'
        : '${applicant.firstName} ${applicant.lastName}'.trim();
    final dateFormat = DateFormat.yMMMd();
    final subtitle = [
      if (applicant != null && applicant.university.isNotEmpty) applicant.university,
      if (applicant != null && applicant.studyField.isNotEmpty) applicant.studyField,
    ].join(' • ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(name, style: Theme.of(context).textTheme.titleMedium),
                ),
                ApplicationStatusChip(status: application.status),
              ],
            ),
            if (subtitle.isNotEmpty) Text(subtitle),
            const SizedBox(height: 8),
            Text('Budget ${application.budgetRange}'
                '  •  Move-in ${dateFormat.format(application.preferredMoveInDate.toLocal())}'),
            if (application.message.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(application.message),
            ],
            if (application.status == ApplicationStatus.pending) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: busy ? null : onReject,
                    child: const Text('Reject'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: busy ? null : onApprove,
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Approve'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
