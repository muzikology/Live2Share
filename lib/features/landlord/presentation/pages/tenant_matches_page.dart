import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:live2share/core/models/accommodation.dart';
import 'package:live2share/core/services/listings_api.dart';

class TenantMatchesPage extends StatefulWidget {
  final int accommodationId;

  const TenantMatchesPage({super.key, required this.accommodationId});

  @override
  State<TenantMatchesPage> createState() => _TenantMatchesPageState();
}

class _TenantMatchesPageState extends State<TenantMatchesPage> {
  bool _isLoading = true;
  List<TenantMatch> _matches = [];
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadMatches();
  }

  Future<void> _loadMatches() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final matches = await ListingsApi.getTenantMatches(widget.accommodationId);
      if (!mounted) return;
      setState(() {
        _matches = matches;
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
        title: const Text('Matching tenants'),
        actions: [
          IconButton(
            onPressed: _loadMatches,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadMatches,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage.isNotEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline, size: 56, color: Colors.red),
                          const SizedBox(height: 16),
                          Text(
                            'Unable to load tenant matches',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _loadMatches,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _matches.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.search_off, size: 56, color: Colors.grey),
                              const SizedBox(height: 16),
                              const Text(
                                'No matching tenants yet',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Check back later as more tenants set their preferences.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _matches.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final match = _matches[index];
                          final tenant = match.tenant;

                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 24,
                                        backgroundImage: tenant.profileImage != null
                                            ? CachedNetworkImageProvider(tenant.profileImage!)
                                            : null,
                                        child: tenant.profileImage == null
                                            ? Text(tenant.firstName.isNotEmpty ? tenant.firstName[0] : '?')
                                            : null,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    tenant.fullName,
                                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                                  ),
                                                ),
                                                if (tenant.isVerified) ...[
                                                  const SizedBox(width: 4),
                                                  const Icon(Icons.verified, size: 16, color: Colors.blue),
                                                ],
                                              ],
                                            ),
                                            if (tenant.university != null)
                                              Text(
                                                tenant.university!,
                                                style: const TextStyle(color: Colors.grey),
                                              ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.green.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '${match.matchScore}% match',
                                          style: const TextStyle(
                                            color: Colors.green,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (tenant.bio != null) ...[
                                    const SizedBox(height: 12),
                                    Text(tenant.bio!),
                                  ],
                                  if (tenant.email.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        const Icon(Icons.email_outlined, size: 16, color: Colors.blueGrey),
                                        const SizedBox(width: 6),
                                        Expanded(child: Text(tenant.email, overflow: TextOverflow.ellipsis)),
                                      ],
                                    ),
                                  ],
                                  if (tenant.phone != null && tenant.phone!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        const Icon(Icons.phone_outlined, size: 16, color: Colors.blueGrey),
                                        const SizedBox(width: 6),
                                        Text(tenant.phone!),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}
