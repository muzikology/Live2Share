import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/room.dart';
import 'package:live2share/core/services/listings_api.dart';

/// Landlord view for adding, editing availability of, and removing a listing's rooms.
class ManageRoomsPage extends StatefulWidget {
  const ManageRoomsPage({super.key, required this.accommodationId});

  final int accommodationId;

  @override
  State<ManageRoomsPage> createState() => _ManageRoomsPageState();
}

class _ManageRoomsPageState extends State<ManageRoomsPage> {
  late Future<List<Room>> _rooms = ListingsApi.getRooms(widget.accommodationId);

  void _reload() => setState(() => _rooms = ListingsApi.getRooms(widget.accommodationId));

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _addRoom() async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _AddRoomDialog(),
    );
    if (data == null) return;
    await _run(() => ListingsApi.createRoom(widget.accommodationId, data));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/landlord-dashboard'),
        ),
        title: const Text('Rooms'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addRoom,
        icon: const Icon(Icons.add),
        label: const Text('Add room'),
      ),
      body: FutureBuilder<List<Room>>(
        future: _rooms,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(snapshot.error.toString().replaceFirst('Exception: ', '')),
                  TextButton(onPressed: _reload, child: const Text('Retry')),
                ],
              ),
            );
          }
          final rooms = snapshot.data!;
          if (rooms.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No rooms yet. Add the rooms tenants can apply for individually.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: rooms.length,
            itemBuilder: (context, index) {
              final room = rooms[index];
              return Card(
                child: ListTile(
                  title: Text(room.name),
                  subtitle: Text('R${room.monthlyRent.toStringAsFixed(0)} / month'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButton<String>(
                        value: room.status,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'available', child: Text('Available')),
                          DropdownMenuItem(value: 'reserved', child: Text('Reserved')),
                          DropdownMenuItem(value: 'occupied', child: Text('Occupied')),
                        ],
                        onChanged: (status) {
                          if (status == null || status == room.status) return;
                          _run(() => ListingsApi.updateRoom(
                              widget.accommodationId, room.id, {'status': status}));
                        },
                      ),
                      IconButton(
                        tooltip: 'Delete room',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _run(
                            () => ListingsApi.deleteRoom(widget.accommodationId, room.id)),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AddRoomDialog extends StatefulWidget {
  const _AddRoomDialog();

  @override
  State<_AddRoomDialog> createState() => _AddRoomDialogState();
}

class _AddRoomDialogState extends State<_AddRoomDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _rent = TextEditingController();
  bool _furnished = false;
  bool _privateBathroom = false;

  @override
  void dispose() {
    _name.dispose();
    _rent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add room'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name (e.g. Room 1)'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              TextFormField(
                controller: _rent,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Monthly rent (R)'),
                validator: (v) {
                  final n = double.tryParse(v ?? '');
                  return (n == null || n < 0) ? 'Enter a valid amount' : null;
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Furnished'),
                value: _furnished,
                onChanged: (v) => setState(() => _furnished = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Private bathroom'),
                value: _privateBathroom,
                onChanged: (v) => setState(() => _privateBathroom = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'monthlyRent': double.parse(_rent.text),
              'furnished': _furnished,
              'hasPrivateBathroom': _privateBathroom,
            });
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
