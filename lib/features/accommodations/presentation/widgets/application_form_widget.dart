import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/models/room.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:live2share/core/services/auth_service.dart';

class ApplicationFormWidget extends ConsumerStatefulWidget {
  final int accommodationId;
  final ScrollController scrollController;
  final VoidCallback onSuccess;

  const ApplicationFormWidget({
    super.key,
    required this.accommodationId,
    required this.scrollController,
    required this.onSuccess,
  });

  @override
  ConsumerState<ApplicationFormWidget> createState() => _ApplicationFormWidgetState();
}

class _ApplicationFormWidgetState extends ConsumerState<ApplicationFormWidget> {
  final _formKey = GlobalKey<FormState>();
  final _messageController = TextEditingController();
  DateTime? _selectedMoveInDate;
  String? _selectedBudgetRange;
  List<Room> _rooms = const [];
  int? _selectedRoomId;

  @override
  void initState() {
    super.initState();
    ListingsApi.getRooms(widget.accommodationId).then((rooms) {
      if (mounted) setState(() => _rooms = rooms);
    }).catchError((_) {
      // Listings without rooms (or a failed lookup) fall back to the whole-listing flow;
      // the server still enforces a room choice where one is required.
    });
  }

  final List<String> _budgetRanges = [
    'R2000-R4000',
    'R4000-R6000',
    'R6000-R8000',
    'R8000-R10000',
    'R10000+',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Handle
        Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
            color: Colors.grey[300],
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        
        Text(
          'Apply for this Accommodation',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 24),
        
        Expanded(
          child: Form(
            key: _formKey,
            child: ListView(
              controller: widget.scrollController,
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                if (_rooms.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    value: _selectedRoomId,
                    decoration: const InputDecoration(
                      labelText: 'Room',
                      prefixIcon: Icon(Icons.bed_outlined),
                    ),
                    items: [
                      for (final room in _rooms.where((r) => r.isAvailable))
                        DropdownMenuItem(
                          value: room.id,
                          child: Text('${room.name} - R${room.monthlyRent.toStringAsFixed(0)}/month'),
                        ),
                    ],
                    onChanged: (value) => setState(() => _selectedRoomId = value),
                    validator: (value) => value == null ? 'Please choose a room' : null,
                  ),
                  const SizedBox(height: 16),
                ],
                // Move-in Date
                TextFormField(
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Preferred Move-in Date',
                    prefixIcon: Icon(Icons.calendar_today),
                    suffixIcon: Icon(Icons.arrow_drop_down),
                  ),
                  controller: TextEditingController(
                    text: _selectedMoveInDate != null
                        ? DateFormat('yyyy-MM-dd').format(_selectedMoveInDate!)
                        : '',
                  ),
                  onTap: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (date != null) {
                      setState(() {
                        _selectedMoveInDate = date;
                      });
                    }
                  },
                  validator: (value) {
                    if (_selectedMoveInDate == null) {
                      return 'Please select a move-in date';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                
                // Budget Range
                DropdownButtonFormField<String>(
                  value: _selectedBudgetRange,
                  decoration: const InputDecoration(
                    labelText: 'Monthly Budget Range',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  items: _budgetRanges.map((range) => DropdownMenuItem(
                    value: range,
                    child: Text(range),
                  )).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedBudgetRange = value;
                    });
                  },
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please select your budget range';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                
                // Message
                TextFormField(
                  controller: _messageController,
                  decoration: const InputDecoration(
                    labelText: 'Message to Landlord',
                    hintText: 'Tell the landlord about yourself, your study habits, lifestyle, and why you\'d be a great roommate...',
                    prefixIcon: Icon(Icons.message),
                    alignLabelWithHint: true,
                  ),
                  maxLines: 6,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please write a message to the landlord';
                    }
                    if (value.trim().length < 50) {
                      return 'Please provide a more detailed message (at least 50 characters)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                
                // Tips Card
                Card(
                  color: Colors.blue[50],
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.lightbulb, color: Colors.blue[700], size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Application Tips',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.blue[700],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '• Mention your university and field of study\n'
                          '• Describe your lifestyle and study habits\n'
                          '• Explain why you\'d be a good roommate\n'
                          '• Include any relevant experience with shared living',
                          style: TextStyle(
                            color: Colors.blue[700],
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                // Submit
                ElevatedButton(
                  onPressed: _submitApplication,
                  child: const Text('Submit Application'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _submitApplication() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {});

    try {
      // Get current user id from AuthService (SharedPreferences)
      final apiServiceDio = ref.read(apiServiceProvider);
      final authService = AuthService(apiServiceDio.dio);
      final currentUser = await authService.getCurrentUser();
      if (currentUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please log in to apply')));
        return;
      }

      final applicantId = currentUser['id'] as int?;
      if (applicantId == null) {
        throw Exception('Invalid current user');
      }

      final moveIn = _selectedMoveInDate!.toIso8601String();
      final budget = _selectedBudgetRange!;
      final message = _messageController.text.trim();

      await ListingsApi.createApplication(
        accommodationId: widget.accommodationId,
        applicantId: applicantId,
        message: message,
        preferredMoveInDate: DateTime.parse(moveIn),
        budgetRange: budget,
        roomId: _selectedRoomId,
      );

      widget.onSuccess();
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Application submitted')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to submit: ${e.toString()}')));
      }
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }
}
