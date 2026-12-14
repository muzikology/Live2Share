import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/models.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:live2share/core/services/auth_service.dart';
import 'package:cached_network_image/cached_network_image.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  User? _user;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final apiService = ref.read(apiServiceProvider);
      final authService = AuthService(apiService.dio);

      final userData = await authService.getCurrentUserFromApi();
      if (!mounted) return;

      setState(() {
        _user = User.fromJson(userData);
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

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final apiService = ref.read(apiServiceProvider);
      final authService = AuthService(apiService.dio);
      await authService.logout();

      if (mounted) {
        context.go('/login');
      }
    }
  }

  Future<void> _editRoommatePreferences(User user) async {
    final traits = {...?user.lifestyle};
    final options = {'Quiet', 'Social', 'Outgoing', ...traits};
    var routine = user.sleepSchedule ?? '';
    final routines = {
      '': 'Not specified',
      'early': 'Early riser',
      'normal': 'Flexible',
      'late': 'Night owl',
      if (routine.isNotEmpty && !['early', 'normal', 'late'].contains(routine))
        routine: routine,
    };
    var cleanliness = (user.cleanlinessLevel ?? 0).clamp(0, 10);
    final updates = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Roommate preferences'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                  'Optional. These choices help compare living preferences.'),
              Wrap(
                spacing: 8,
                children: [
                  for (final option in options)
                    FilterChip(
                      label: Text(option),
                      selected: traits.contains(option),
                      onSelected: (selected) => update(() {
                        if (selected) {
                          traits.add(option);
                        } else {
                          traits.remove(option);
                        }
                      }),
                    ),
                ],
              ),
              DropdownButtonFormField<String>(
                initialValue: routine,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Daily routine'),
                items: [
                  for (final entry in routines.entries)
                    DropdownMenuItem(
                        value: entry.key, child: Text(entry.value)),
                ],
                onChanged: (value) => routine = value ?? '',
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: cleanliness,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Cleanliness'),
                items: [
                  const DropdownMenuItem(
                      value: 0, child: Text('Not specified')),
                  for (var level = 1; level <= 10; level++)
                    DropdownMenuItem(value: level, child: Text('$level / 10')),
                ],
                onChanged: (value) => cleanliness = value ?? 0,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, {
                'lifestyle': traits.toList(),
                'sleepSchedule': routine.isEmpty ? null : routine,
                'cleanlinessLevel': cleanliness == 0 ? null : cleanliness,
              }),
              child: const Text('Save preferences'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || updates == null) return;
    try {
      await ref.read(apiServiceProvider).put('/users/me', data: updates);
      if (mounted) await _loadProfile();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save roommate preferences: $e')),
      );
    }
  }

  Future<void> _startEmailVerification() async {
    final apiService = ref.read(apiServiceProvider);
    final authService = AuthService(apiService.dio);

    try {
      final result = await authService.sendVerificationEmail();
      if (!mounted) return;

      final devCode = result['code']?.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                result['message']?.toString() ?? 'Verification code sent')),
      );
      await _showVerifyCodeDialog(authService, devCode: devCode);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _showVerifyCodeDialog(AuthService authService,
      {String? devCode}) async {
    final codeController = TextEditingController(text: devCode ?? '');
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Verify your email'),
              scrollable: true,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                      'Enter the 6-digit code we sent to your email address.'),
                  const SizedBox(height: 16),
                  TextField(
                    controller: codeController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Verification code',
                      counterText: '',
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 8),
                    Text(dialogError!,
                        style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final code = codeController.text.trim();
                    if (code.isEmpty) {
                      setDialogState(() =>
                          dialogError = 'Please enter the verification code');
                      return;
                    }
                    try {
                      await authService.verifyEmail(code: code);
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop();
                      }
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Email verified successfully')),
                        );
                        await _loadProfile();
                      }
                    } catch (e) {
                      if (dialogContext.mounted) {
                        setDialogState(() => dialogError = e.toString());
                      }
                    }
                  },
                  child: const Text('Verify'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(_errorMessage!),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadProfile,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(child: Text('User not found')),
      );
    }

    final user = _user!;
    final isTenant = user.userType == 'tenant';
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: RefreshIndicator(
        onRefresh: _loadProfile,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 720),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    color: colors.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 36,
                              foregroundImage:
                                  user.profileImage?.isNotEmpty == true
                                      ? CachedNetworkImageProvider(
                                          user.profileImage!)
                                      : null,
                              child: Text(
                                user.firstName.isEmpty
                                    ? '?'
                                    : user.firstName.characters.first
                                        .toUpperCase(),
                                style:
                                    Theme.of(context).textTheme.headlineSmall,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              user.fullName.trim(),
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(
                                    color: colors.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            Text(
                              isTenant ? 'Tenant' : 'Landlord',
                              style:
                                  TextStyle(color: colors.onPrimaryContainer),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (isTenant) ...[
                    const SizedBox(height: 24),
                    _buildSectionTitle('Find your next home'),
                    Card(
                      child: Column(
                        children: [
                          _shortcut(
                              Icons.people_outline,
                              'Find a roommate',
                              'Discover people with compatible housing preferences',
                              '/roommates'),
                          _shortcut(
                              Icons.inbox_outlined,
                              'Roommate requests',
                              'Manage sent and received requests',
                              '/roommate-requests'),
                          _shortcut(
                              Icons.tune,
                              'My preferences',
                              'Update your budget, areas and move-in date',
                              '/tenant-preferences'),
                          ListTile(
                            leading: const Icon(Icons.nightlight_outlined),
                            title: const Text('Roommate preferences'),
                            subtitle: const Text(
                                'Set your lifestyle, routine and cleanliness'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _editRoommatePreferences(user),
                          ),
                          _shortcut(
                              Icons.home_work_outlined,
                              'Property matches',
                              'Browse homes based on your preferences',
                              '/property-matches'),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _buildSectionTitle('Contact Information'),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.email),
                          title: const Text('Email'),
                          subtitle: Text(_user!.email),
                          trailing: _user!.isEmailVerified
                              ? const Tooltip(
                                  message: 'Email verified',
                                  child: Icon(Icons.verified_outlined),
                                )
                              : null,
                        ),
                        if (!_user!.isEmailVerified)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                  16, 0, 16, 8),
                              child: OutlinedButton(
                                onPressed: _startEmailVerification,
                                child: const Text('Verify email'),
                              ),
                            ),
                          ),
                        if (_user!.phone != null)
                          ListTile(
                            leading: const Icon(Icons.phone),
                            title: const Text('Phone'),
                            subtitle: Text(_user!.isPhoneVerified
                                ? _user!.phone!
                                : '${_user!.phone!}\nNot verified'),
                            trailing: _user!.isPhoneVerified
                                ? const Icon(Icons.verified,
                                    color: Colors.green)
                                : null,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Student Information (if tenant)
                  if (isTenant &&
                      (user.university?.isNotEmpty == true ||
                          user.studyField?.isNotEmpty == true ||
                          user.yearOfStudy != null)) ...[
                    _buildSectionTitle('Student Information'),
                    Card(
                      child: Column(
                        children: [
                          if (user.university?.isNotEmpty == true)
                            ListTile(
                              leading: const Icon(Icons.school),
                              title: const Text('University'),
                              subtitle: Text(_user!.university!),
                            ),
                          if (user.studyField?.isNotEmpty == true)
                            ListTile(
                              leading: const Icon(Icons.menu_book),
                              title: const Text('Field of Study'),
                              subtitle: Text(_user!.studyField!),
                            ),
                          if (_user!.yearOfStudy != null)
                            ListTile(
                              leading: const Icon(Icons.calendar_today),
                              title: const Text('Year of Study'),
                              subtitle: Text('Year ${_user!.yearOfStudy}'),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // About
                  if (_user!.bio != null) ...[
                    _buildSectionTitle('About'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(_user!.bio!),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Lifestyle (if tenant)
                  if (_user!.userType == 'tenant' &&
                      _user!.lifestyle != null &&
                      _user!.lifestyle!.isNotEmpty) ...[
                    _buildSectionTitle('Lifestyle'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _user!.lifestyle!.map((trait) {
                            return Chip(
                              label: Text(trait),
                              backgroundColor: Colors.blue[50],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Hobbies
                  if (_user!.hobbies != null && _user!.hobbies!.isNotEmpty) ...[
                    _buildSectionTitle('Hobbies & Interests'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _user!.hobbies!.map((hobby) {
                            return Chip(
                              label: Text(hobby),
                              backgroundColor: Colors.green[50],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Preferences
                  if (_user!.preferences != null &&
                      _user!.preferences!.isNotEmpty) ...[
                    _buildSectionTitle('Preferences'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _user!.preferences!.map((pref) {
                            return Chip(
                              label: Text(pref),
                              backgroundColor: Colors.purple[50],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Compatibility Scores (if tenant)
                  if (isTenant &&
                      (user.cleanlinessLevel != null ||
                          user.noiseLevel != null)) ...[
                    _buildSectionTitle('Living preferences'),
                    Card(
                      child: Column(
                        children: [
                          if (_user!.cleanlinessLevel != null)
                            _buildScoreSlider(
                              'Cleanliness Level',
                              _user!.cleanlinessLevel!,
                              Icons.cleaning_services,
                            ),
                          if (_user!.noiseLevel != null)
                            _buildScoreSlider(
                              'Noise Level',
                              _user!.noiseLevel!,
                              Icons.volume_up,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  if (AuthService.canManageListings(user.userType)) ...[
                    _buildSectionTitle('Manage your properties'),
                    Card(
                      child: Column(
                        children: [
                          _shortcut(
                              Icons.dashboard_outlined,
                              'Landlord dashboard',
                              'View listings and manage enquiries',
                              '/landlord-dashboard'),
                          _shortcut(
                              Icons.add_home_outlined,
                              'Add a property',
                              'Create a new rental listing',
                              '/list-accommodation'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Account Actions
                  _buildSectionTitle('Account and privacy'),
                  Card(
                    child: Column(
                      children: [
                        _shortcut(
                            Icons.bookmark_border,
                            'Saved properties',
                            'Return to properties you have saved',
                            '/saved-properties'),
                        _shortcut(
                            Icons.notifications_outlined,
                            'Email preferences',
                            'Choose which updates to receive',
                            '/email-settings'),
                        ListTile(
                          leading: const Icon(Icons.shield_outlined),
                          title: const Text('What other people can see'),
                          subtitle: const Text(
                              'Profile visibility and private contact details'),
                          onTap: () => showModalBottomSheet<void>(
                            context: context,
                            builder: (context) => const SafeArea(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
                                child: Text(
                                    'Other members can see your public profile and shared preferences. '
                                    'Your contact details are not part of the public profile. '
                                    'Use in-app messages to decide what you want to share.'),
                              ),
                            ),
                          ),
                        ),
                        ListTile(
                          leading: const Icon(Icons.logout, color: Colors.red),
                          title: const Text('Logout',
                              style: TextStyle(color: Colors.red)),
                          onTap: _logout,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shortcut(IconData icon, String title, String subtitle, String path) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(path),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildScoreSlider(String label, int value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: value.toDouble(),
                  min: 1,
                  max: 10,
                  divisions: 9,
                  label: value.toString(),
                  onChanged: null, // Read-only
                ),
              ),
              Text(
                '$value/10',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
