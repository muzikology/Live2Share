import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/models/models.dart';
import '../../../../core/services/dio_api_service.dart';
import '../../../../core/widgets/action_feedback.dart';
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

class _RoommateMatchesPageState extends ConsumerState<RoommateMatchesPage> {
  List<RoommateMatch> _matches = [];
  bool _isLoading = true;
  String? _error;
  double _minCompatibility = 0;

  @override
  void initState() {
    super.initState();
    _loadMatches();
  }

  Future<void> _loadMatches() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final apiService = ref.read(apiServiceProvider);
      final queryParams = <String, dynamic>{
        'minCompatibility': _minCompatibility.toInt(),
      };

      final response = await apiService.get(
        '/roommates/potential',
        queryParameters: queryParams,
      );

      if (!mounted) return;

      setState(() {
        _matches = (response.data as List)
            .map((json) => RoommateMatch.fromJson(json))
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find a roommate'),
        actions: [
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
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const ActionProgress(
        message: 'Finding compatible people',
        detail: 'Comparing the preferences you and others have shared.',
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'Could not load matches',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadMatches,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_matches.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No compatible matches yet',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Complete your profile or adjust your matching filters',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _showFilters,
              icon: const Icon(Icons.filter_list),
              label: const Text('Adjust Filters'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadMatches,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _matches.length,
        itemBuilder: (context, index) {
          final match = _matches[index];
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
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text(
                          score == null ? '—' : '$score%',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: colors.onSecondaryContainer,
                          ),
                        ),
                        Text(
                          score == null ? 'Not scored' : 'Match',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.onSecondaryContainer,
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
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Compatibility reflects shared preferences, not identity or safety.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: Colors.blue[700],
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
