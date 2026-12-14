import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';

class EmailSettingsPage extends ConsumerStatefulWidget {
  const EmailSettingsPage({super.key});

  @override
  ConsumerState<EmailSettingsPage> createState() => _EmailSettingsPageState();
}

class _EmailSettingsPageState extends ConsumerState<EmailSettingsPage> {
  late Future<Map<String, dynamic>> _preferences = _fetch();
  bool _saving = false;

  Future<Map<String, dynamic>> _fetch() async {
    final response =
        await ref.read(apiServiceProvider).get('/email/preferences');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> _update(String field, bool value) async {
    setState(() => _saving = true);
    try {
      final response = await ref.read(apiServiceProvider).put(
        '/email/preferences',
        data: {field: value},
      );
      if (!mounted) return;
      setState(() => _preferences =
          Future.value(Map<String, dynamic>.from(response.data as Map)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save your preference. Try again.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Email preferences')),
        body: MarketWidth(
            maxWidth: 680,
            child: FutureBuilder(
              future: _preferences,
              builder: (context, snapshot) {
                final values = snapshot.data;
                if (snapshot.hasError) {
                  return Center(
                      child: MarketState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Could not load preferences',
                          detail: 'Try again when you are connected.',
                          actionLabel: 'Retry',
                          onAction: () =>
                              setState(() => _preferences = _fetch())));
                }
                if (values == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ListView(padding: const EdgeInsets.all(16), children: [
                  const MarketHeading(
                      title: 'Choose what you receive',
                      detail:
                          'Account security emails are always sent when needed.'),
                  const SizedBox(height: 14),
                  Card(
                      child: Column(children: [
                    SwitchListTile(
                      title: const Text('Activity emails'),
                      subtitle: const Text(
                          'Enquiries, applications and other account activity'),
                      value: values['emailNotificationsEnabled'] == true,
                      onChanged: _saving
                          ? null
                          : (value) =>
                              _update('emailNotificationsEnabled', value),
                    ),
                    SwitchListTile(
                      title: const Text('News and offers'),
                      subtitle: const Text('Optional Live2Share updates'),
                      value: values['marketingOptIn'] == true,
                      onChanged: _saving
                          ? null
                          : (value) => _update('marketingOptIn', value),
                    ),
                  ])),
                ]);
              },
            )),
      );
}
