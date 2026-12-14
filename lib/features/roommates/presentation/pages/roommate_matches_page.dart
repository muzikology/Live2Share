import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/models/models.dart';
import '../../../../core/services/dio_api_service.dart';
import '../../../../core/widgets/action_feedback.dart';
import '../../../../core/widgets/marketplace_ui.dart';
import 'roommate_profile_page.dart';

class RoommateMatch {
  final User user;
  final int? compatibilityScore;

  RoommateMatch({
    required this.user,
    required this.compatibilityScore,
  });

  factory RoommateMatch.fromJson(Map<String, dynamic> json) {
    final userJson = json['user'] as Map<String, dynamic>? ?? json;
    return RoommateMatch(
      user: User.fromJson(userJson),
      compatibilityScore: (json['compatibilityScore'] as num?)?.toInt(),
    );
  }
}

class RoommateMatchesPage extends ConsumerStatefulWidget {
  const RoommateMatchesPage({super.key});

  @override
  ConsumerState<RoommateMatchesPage> createState() =>
      _RoommateMatchesPageState();
}

enum _MatchesFailure {
  tenantOnly,
  suspended,
  forbidden,
  session,
  network,
  unavailable
}

class _RoommateMatchesPageState extends ConsumerState<RoommateMatchesPage> {
  List<RoommateMatch> _matches = [];
  bool _isLoading = true;
  _MatchesFailure? _failure;
  double _minCompatibility = 0;

  @override
  void initState() {
    super.initState();
    _loadMatches();
  }

  Future<void> _loadMatches() async {
    setState(() {
      _isLoading = true;
      _failure = null;
    });

    try {
      final apiService = ref.read(apiServiceProvider);
      final queryParams = <String, dynamic>{
        'minCompatibility': _minCompatibility.toInt(),
      };

      final response = await apiService.dio.get(
        '/roommates/potential',
        queryParameters: queryParams,
      );

      final matches = (response.data as List)
          .map((json) => RoommateMatch.fromJson(json))
          .toList();
      if (!mounted) return;
      setState(() {
        _matches = matches;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _failure =
            e is DioException ? _classify(e) : _MatchesFailure.unavailable;
        _isLoading = false;
      });
    }
  }

  _MatchesFailure _classify(DioException error) {
    final response = error.response;
    if (response?.statusCode == 401) return _MatchesFailure.session;
    if (response?.statusCode == 403) {
      final body = response?.data;
      final message = body is Map ? body['message'] : null;
      return switch (message) {
        'This action requires tenant privileges' => _MatchesFailure.tenantOnly,
        'Your account has been suspended' => _MatchesFailure.suspended,
        _ => _MatchesFailure.forbidden,
      };
    }
    return switch (error.type) {
      DioExceptionType.connectionError ||
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout =>
        _MatchesFailure.network,
      _ => _MatchesFailure.unavailable,
    };
  }

  void _showFilters() {
    var threshold = _minCompatibility;
    showModalBottomSheet(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Filters',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),

              // Minimum Compatibility
              Text(
                threshold == 0
                    ? 'Show all profiles'
                    : 'Minimum compatibility: ${threshold.toInt()}%',
                style: const TextStyle(fontSize: 16),
              ),
              Slider(
                value: threshold,
                min: 0,
                max: 100,
                divisions: 10,
                label: '${threshold.toInt()}%',
                onChanged: (value) {
                  setModalState(() => threshold = value);
                },
              ),
              const SizedBox(height: 24),

              // Apply button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _minCompatibility = threshold;
                    _loadMatches();
                  },
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Apply Filters'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canUseMatching = switch (_failure) {
      _MatchesFailure.tenantOnly ||
      _MatchesFailure.suspended ||
      _MatchesFailure.forbidden ||
      _MatchesFailure.session =>
        false,
      _ => true,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find your people'),
        actions: [
          if (canUseMatching) ...[
            IconButton(
              tooltip: 'Roommate requests',
              icon: const Icon(Icons.inbox_outlined),
              onPressed: () => context.push('/roommate-requests'),
            ),
            IconButton(
              tooltip: 'Matching filters',
              icon: const Icon(Icons.filter_list),
              onPressed: _showFilters,
            ),
          ],
        ],
      ),
      body: MarketWidth(maxWidth: 760, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const ActionProgress(
        message: 'Finding compatible people',
        detail: 'Comparing the preferences you and others have shared.',
      );
    }

    if (_failure case final failure?) {
      return Center(
          child: switch (failure) {
        _MatchesFailure.tenantOnly => MarketState(
            icon: Icons.people_outline,
            title: 'Roommate matching is for renters',
            detail:
                'Landlord and agent accounts can find prospective tenants from their property dashboard.',
            actionLabel: 'Open profile',
            onAction: () => context.go('/profile'),
          ),
        _MatchesFailure.session => MarketState(
            icon: Icons.lock_outline,
            title: 'Sign in to find your people',
            detail: 'Your session has ended.',
            actionLabel: 'Sign in',
            onAction: () => context.go('/login'),
          ),
        _MatchesFailure.suspended => const MarketState(
            icon: Icons.lock_outline,
            title: 'Your account is suspended',
            detail:
                'Roommate matching is unavailable while your account is suspended.',
          ),
        _MatchesFailure.forbidden => const MarketState(
            icon: Icons.lock_outline,
            title: 'Matching is unavailable for this account',
            detail:
                'This account does not currently have access to roommate matching.',
          ),
        _MatchesFailure.network || _MatchesFailure.unavailable => MarketState(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load matches',
            detail: failure == _MatchesFailure.network
                ? 'Check your connection and try again.'
                : 'We couldn’t load matches right now. Please try again.',
            actionLabel: 'Retry',
            onAction: _loadMatches,
          ),
      });
    }

    if (_matches.isEmpty) {
      return Center(
          child: MarketState(
              icon: Icons.people_outline,
              title: 'No matches yet',
              detail: 'Complete your profile or adjust your matching filters.',
              actionLabel: 'Adjust filters',
              onAction: _showFilters));
    }

    return RefreshIndicator(
      onRefresh: _loadMatches,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _matches.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: MarketHeading(
                kicker: 'ROOMMATE MATCHING',
                title: 'Start with how you live',
                detail:
                    'Compare stated preferences before you connect. A match is not a safety or character assessment.',
              ),
            );
          }
          final match = _matches[index - 1];
          return _buildMatchCard(match);
        },
      ),
    );
  }

  Widget _buildMatchCard(RoommateMatch match) {
    final colors = Theme.of(context).colorScheme;
    final score = match.compatibilityScore;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => RoommateProfilePage(
                userId: match.user.id,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  // Profile Image
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundImage: match.user.profileImage != null
                            ? CachedNetworkImageProvider(
                                match.user.profileImage!)
                            : null,
                        child: match.user.profileImage == null
                            ? Text(
                                (match.user.firstName.isNotEmpty
                                        ? match.user.firstName[0]
                                        : '?')
                                    .toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                      if (match.user.isVerified)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.verified,
                              size: 18,
                              color: Colors.blue,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 16),

                  // User Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          match.user.fullName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (match.user.university != null)
                          Row(
                            children: [
                              const Icon(Icons.school,
                                  size: 14, color: Colors.grey),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  match.user.university!,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey[700],
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        if (match.user.studyField != null)
                          Text(
                            match.user.studyField!,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Compatibility Score
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text(
                          score == null ? '—' : '$score%',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        Text(
                          score == null ? 'Not scored' : 'Match',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Bio preview
              if (match.user.bio != null) ...[
                const SizedBox(height: 12),
                Text(
                  match.user.bio!,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[700],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],

              // Tags
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (match.user.cleanlinessLevel != null)
                    _buildTag('Cleanliness: ${match.user.cleanlinessLevel}/10'),
                  if (match.user.noiseLevel != null)
                    _buildTag('Noise: ${match.user.noiseLevel}/10'),
                  if (match.user.lifestyle != null &&
                      match.user.lifestyle!.isNotEmpty)
                    ...match.user.lifestyle!
                        .take(2)
                        .map((item) => _buildTag(item)),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Text('View compatibility and profile',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(color: colors.primary)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
