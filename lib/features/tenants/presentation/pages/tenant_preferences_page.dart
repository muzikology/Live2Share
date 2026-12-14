import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/services/listings_api.dart';

class TenantPreferencesPage extends StatefulWidget {
  const TenantPreferencesPage({super.key});

  @override
  State<TenantPreferencesPage> createState() => _TenantPreferencesPageState();
}

class _TenantPreferencesPageState extends State<TenantPreferencesPage> {
  final _formKey = GlobalKey<FormState>();
  final _budgetController = TextEditingController();
  final _cityController = TextEditingController();
  final _suburbsController = TextEditingController();
  final _minBedroomsController = TextEditingController(text: '1');
  final _maxBedroomsController = TextEditingController(text: '2');

  DateTime? _moveInDate;
  bool _pets = false;
  bool _furnishedRequired = false;
  bool _needsParking = false;
  bool _fibreRequired = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  @override
  void dispose() {
    _budgetController.dispose();
    _cityController.dispose();
    _suburbsController.dispose();
    _minBedroomsController.dispose();
    _maxBedroomsController.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    try {
      final preferences = await ListingsApi.getTenantPreferences();
      if (!mounted) return;

      if (preferences.isEmpty) return;

      setState(() {
        _budgetController.text = preferences['monthlyBudget']?.toString() ?? '';
        _cityController.text = preferences['preferredCity']?.toString() ?? '';
        _suburbsController.text = (preferences['preferredSuburbs'] is List)
            ? (preferences['preferredSuburbs'] as List).join(', ')
            : '';
        _minBedroomsController.text = (preferences['minBedrooms'] ?? 1).toString();
        _maxBedroomsController.text = (preferences['maxBedrooms'] ?? 2).toString();
        _pets = preferences['pets'] == true;
        _furnishedRequired = preferences['furnishedRequired'] == true;
        _needsParking = preferences['needsParking'] == true;
        _fibreRequired = preferences['fibreRequired'] == true;
        if (preferences['moveInDate'] != null) {
          _moveInDate = DateTime.tryParse(preferences['moveInDate'].toString());
        }
      });
    } catch (_) {
      // Ignore and let the form remain blank; user can fill it out.
    }
  }

  Future<void> _pickMoveInDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _moveInDate ?? DateTime.now().add(const Duration(days: 14)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );

    if (picked != null) {
      setState(() => _moveInDate = picked);
    }
  }

  Future<void> _savePreferences() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      final suburbs = _suburbsController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final payload = {
        'monthlyBudget': double.tryParse(_budgetController.text) ?? 0,
        'preferredCity': _cityController.text.trim(),
        'preferredSuburbs': suburbs,
        'minBedrooms': int.tryParse(_minBedroomsController.text) ?? 1,
        'maxBedrooms': int.tryParse(_maxBedroomsController.text) ?? 2,
        'pets': _pets,
        'furnishedRequired': _furnishedRequired,
        'needsParking': _needsParking,
        'fibreRequired': _fibreRequired,
        if (_moveInDate != null)
          'moveInDate': _moveInDate!.toIso8601String().split('T').first,
      };

      await ListingsApi.saveTenantPreferences(payload);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tenant preferences saved successfully'),
          backgroundColor: Colors.green,
        ),
      );

      context.go('/property-matches');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My tenant preferences'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tell us what you need in a property',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _budgetController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Monthly budget (R)',
                    border: OutlineInputBorder(),
                    prefixText: 'R ',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your budget';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _cityController,
                  decoration: const InputDecoration(
                    labelText: 'Preferred city',
                    hintText: 'Johannesburg',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty ? 'Preferred city is required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _suburbsController,
                  decoration: const InputDecoration(
                    labelText: 'Preferred suburbs',
                    hintText: 'Melville, Rosebank, Observatory',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _minBedroomsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Min bedrooms',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _maxBedroomsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Max bedrooms',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: _pickMoveInDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Move-in date',
                      border: OutlineInputBorder(),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _moveInDate == null
                              ? 'Select a date'
                              : '${_moveInDate!.day}/${_moveInDate!.month}/${_moveInDate!.year}',
                        ),
                        const Icon(Icons.calendar_today_outlined),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  value: _pets,
                  onChanged: (value) => setState(() => _pets = value),
                  title: const Text('Pets okay'),
                ),
                SwitchListTile(
                  value: _furnishedRequired,
                  onChanged: (value) => setState(() => _furnishedRequired = value),
                  title: const Text('Furnished required'),
                ),
                SwitchListTile(
                  value: _needsParking,
                  onChanged: (value) => setState(() => _needsParking = value),
                  title: const Text('Need parking'),
                ),
                SwitchListTile(
                  value: _fibreRequired,
                  onChanged: (value) => setState(() => _fibreRequired = value),
                  title: const Text('Fibre / WiFi required'),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _savePreferences,
                  icon: const Icon(Icons.save),
                  label: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save preferences'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.go('/property-matches'),
                  icon: const Icon(Icons.search),
                  label: const Text('View property matches'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
