import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/models/models.dart';
import '../../../../core/services/dio_api_service.dart';
import '../../../../core/services/listings_api.dart';
import '../../../../core/theme/app_theme.dart';

class RoommateProfilePage extends ConsumerStatefulWidget {
  const RoommateProfilePage({super.key, required this.userId});

  final int userId;

  @override
  ConsumerState<RoommateProfilePage> createState() =>
      _RoommateProfilePageState();
}

class _RoommateProfilePageState extends ConsumerState<RoommateProfilePage> {
  static const _factorLabels = {
    'budget': 'Budget',
    'location': 'Location',
    'lifestyle': 'Lifestyle',
    'preferences': 'House preferences',
    'cleanliness': 'Cleanliness',
    'routine': 'Daily routine',
    'moveIn': 'Move-in date',
  };

  User? _user;
  int? _score;
  List<Map<String, dynamic>> _factors = [];
  List<String> _reasons = [];
  List<String> _concerns = [];
  List<String> _missing = [];
  bool _isLoading = true;
  String? _error;
  bool _sending = false;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await ref.read(apiServiceProvider).get(
            '/roommates/compatibility/${widget.userId}',
          );
      final data = response.data as Map<String, dynamic>;
      final user = User.fromJson(data['user']);
      final factors = List<Map<String, dynamic>>.from(data['factors'] as List);
      if (!mounted) return;
      setState(() {
        _user = user;
        _score = (data['score'] as num?)?.toInt();
        _factors = factors;
        _reasons = List<String>.from(data['reasons'] as List? ?? const []);
        _concerns = List<String>.from(data['concerns'] as List? ?? const []);
        _missing = List<String>.from(data['missing'] as List? ?? const []);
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

  Future<void> _blockUser() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Block this user?'),
        content: const Text(
            'You will no longer see each other in matches and neither of you can message the other. You can unblock later.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Block')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ListingsApi.blockUser(widget.userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('User blocked')));
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> _sendRequest() async {
    setState(() => _sending = true);
    try {
      await ref.read(apiServiceProvider).post(
        '/roommates/requests',
        data: {'targetUserId': widget.userId},
      );
      if (!mounted) return;
      setState(() => _sent = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Roommate request sent')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not send request: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final user = _user;
    final hasProfile = !_isLoading && _error == null && user != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Roommate profile'),
        actions: [
          if (hasProfile)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'block') _blockUser();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'block', child: Text('Block user')),
              ],
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : !hasProfile
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error ?? 'Could not load this profile'),
                        TextButton(
                            onPressed: _loadProfile,
                            child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 720),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Card(
                            color: colors.primaryContainer,
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  CircleAvatar(
                                    radius: 36,
                                    foregroundImage:
                                        user.profileImage?.isNotEmpty == true
                                            ? CachedNetworkImageProvider(
                                                user.profileImage!)
                                            : null,
                                    child: Text(user.firstName.isEmpty
                                        ? '?'
                                        : user.firstName.characters.first
                                            .toUpperCase()),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    user.fullName.trim(),
                                    style:
                                        theme.textTheme.headlineSmall?.copyWith(
                                      color: colors.onPrimaryContainer,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  if (user.university?.isNotEmpty == true)
                                    Text(user.university!,
                                        textAlign: TextAlign.center),
                                  if (user.studyField?.isNotEmpty == true)
                                    Text(user.studyField!,
                                        textAlign: TextAlign.center),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MarketHeading(
                                    kicker: 'HOW YOU MIGHT SHARE',
                                    title: _score == null
                                        ? 'Not enough shared preferences'
                                        : '$_score% preference match',
                                    detail:
                                        'Only preferences available for both people count. A match does not verify identity or safety.',
                                  ),
                                  const SizedBox(height: 16),
                                  if (_score != null) ...[
                                    LinearProgressIndicator(
                                      value: _score!.clamp(0, 100) / 100,
                                      minHeight: 6,
                                      borderRadius: BorderRadius.circular(8),
                                      semanticsLabel: 'Preference match',
                                      semanticsValue: '$_score percent',
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  for (final reason in _reasons)
                                    ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(Icons.check_circle,
                                          color: AppTheme.successColor),
                                      title: Text(reason),
                                    ),
                                  for (final concern in _concerns)
                                    ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(Icons.warning_amber,
                                          color: AppTheme.warningColor),
                                      title: Text(concern),
                                    ),
                                  if (_missing.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Text(
                                        'Not compared (missing data): ${_missing.join(', ')}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                  if (_factors.isNotEmpty)
                                    ExpansionTile(
                                      title: Text('How this was calculated',
                                          style: theme.textTheme.titleMedium),
                                      childrenPadding:
                                          const EdgeInsets.only(bottom: 8),
                                      expandedCrossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (final factor in _factors)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 8),
                                            child: Text(
                                              '${_factorLabels[factor['key']] ?? factor['key']} '
                                              '(${factor['weight']}% weight): '
                                              '${factor['score'] == null ? 'Not compared' : "${factor['score']}%"}',
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (user.bio?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 16),
                            Text('About', style: theme.textTheme.titleMedium),
                            Text(user.bio!),
                          ],
                          if ([...?user.lifestyle, ...?user.hobbies]
                              .isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final label in [
                                  ...?user.lifestyle,
                                  ...?user.hobbies
                                ])
                                  Chip(label: Text(label)),
                              ],
                            ),
                          ],
                          if (user.guestPolicy?.isNotEmpty == true)
                            Text('Guest policy: ${user.guestPolicy}'),
                        ],
                      ),
                    ),
                  ),
                ),
      bottomNavigationBar: hasProfile
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => context
                          .push('/messages/conversation/${widget.userId}'),
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: const Text('Message'),
                    ),
                    FilledButton.icon(
                      onPressed: _sending || _sent ? null : _sendRequest,
                      icon: const Icon(Icons.person_add_outlined),
                      label: Text(_sent
                          ? 'Request sent'
                          : _sending
                              ? 'Sending…'
                              : 'Send request'),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
