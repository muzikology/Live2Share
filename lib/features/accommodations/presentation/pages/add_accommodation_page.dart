import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/services/places_service.dart';
import 'package:live2share/core/widgets/location_autocomplete_field.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PickedImage {
  const _PickedImage(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class AddAccommodationPage extends ConsumerStatefulWidget {
  const AddAccommodationPage({super.key});

  @override
  ConsumerState<AddAccommodationPage> createState() =>
      _AddAccommodationPageState();
}

class _AddAccommodationPageState extends ConsumerState<AddAccommodationPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final _areaController = TextEditingController();
  final _cityController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _monthlyRentController = TextEditingController();
  final _depositController = TextEditingController();
  final _totalRoomsController = TextEditingController();
  final _availableRoomsController = TextEditingController();
  final _bathroomsController = TextEditingController();

  String _selectedProvince = 'Gauteng';
  String _selectedAccommodationType = 'house';
  bool _hasWifi = true;
  bool _hasParking = false;
  bool _petsAllowed = false;
  bool _isShared = false;
  bool _isSubmitting = false;

  // Photos (limits mirror the server: 10 per listing, 5 MB each)
  static const int _maxImages = 10;
  static const int _maxImageBytes = 5 * 1024 * 1024;
  final _picker = ImagePicker();
  final List<_PickedImage> _images = [];
  String? _uploadStatus;
  final List<String> _provinces = [
    'Gauteng',
    'Western Cape',
    'KwaZulu-Natal',
    'Eastern Cape',
    'Free State',
    'Limpopo',
    'Mpumalanga',
    'Northern Cape',
    'North West',
  ];

  final List<Map<String, String>> _accommodationTypes = [
    {'value': 'house', 'label': 'House'},
    {'value': 'apartment', 'label': 'Apartment'},
    {'value': 'commune', 'label': 'Commune'},
    {'value': 'backyard_room', 'label': 'Backyard Room'},
  ];

  List<String> _amenities = [];
  List<String> _nearbyUniversities = [];
  List<String> _transportLinks = [];
  List<String> _houseRules = [];

  // Exact coordinates resolved from the Google Places autocomplete selection.
  late final PlacesService _placesService;
  double? _latitude;
  double? _longitude;
  bool _isResolvingLocation = false;

  @override
  void initState() {
    super.initState();
    _placesService = PlacesService(Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    )));
  }

  Future<void> _onAddressSelected(PlacePrediction? prediction) async {
    if (prediction == null) {
      setState(() {
        _latitude = null;
        _longitude = null;
      });
      return;
    }

    setState(() => _isResolvingLocation = true);
    final details = await _placesService.getPlaceDetails(prediction.placeId);
    if (!mounted) return;
    setState(() {
      _latitude = details?.latitude;
      _longitude = details?.longitude;
      _isResolvingLocation = false;
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _addressController.dispose();
    _areaController.dispose();
    _cityController.dispose();
    _postalCodeController.dispose();
    _monthlyRentController.dispose();
    _depositController.dispose();
    _totalRoomsController.dispose();
    _availableRoomsController.dispose();
    _bathroomsController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final remaining = _maxImages - _images.length;
    if (remaining <= 0) return;

    try {
      final picked = await _picker.pickMultiImage(
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked.isEmpty) return;

      final added = <_PickedImage>[];
      var tooLarge = 0;
      for (final file in picked.take(remaining)) {
        final bytes = await file.readAsBytes();
        if (bytes.length > _maxImageBytes) {
          tooLarge++;
        } else {
          added.add(_PickedImage(file.name, bytes));
        }
      }
      if (!mounted) return;

      setState(() => _images.addAll(added));

      final notes = <String>[
        if (picked.length > remaining)
          'Only $_maxImages photos are allowed per listing.',
        if (tooLarge > 0) '$tooLarge photo(s) skipped: larger than 5 MB.',
      ];
      if (notes.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(notes.join(' '))),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not select photos: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _submitListing() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final userData = prefs.getString('user_data');
      if (userData == null || userData.isEmpty) {
        throw Exception('Please log in to list a property');
      }

      final Map<String, dynamic> currentUser = json.decode(userData);
      final userId = currentUser['id'];
      if (userId == null) {
        throw Exception('Unable to identify the logged-in landlord');
      }

      final amenities = <String>[];
      if (_hasWifi) amenities.add('WiFi');
      if (_hasParking) amenities.add('Parking');
      if (_petsAllowed) amenities.add('Pets allowed');
      if (_amenities.isNotEmpty) amenities.addAll(_amenities);

      final accommodationData = {
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'address': _addressController.text.trim(),
        'area': _areaController.text.trim(),
        'city': _cityController.text.trim(),
        'province': _selectedProvince,
        'postalCode': _postalCodeController.text.trim(),
        'monthlyRent': double.parse(_monthlyRentController.text),
        'deposit': _depositController.text.trim().isEmpty
            ? null
            : double.parse(_depositController.text),
        'accommodationType': _selectedAccommodationType,
        'totalRooms': int.parse(_totalRoomsController.text),
        'availableRooms': int.parse(_availableRoomsController.text),
        'bathrooms': int.parse(_bathroomsController.text),
        'furnished': false,
        'hasWifi': _hasWifi,
        'hasParking': _hasParking,
        'petsAllowed': _petsAllowed,
        'isShared': _isShared,
        'hasLaundry': false,
        'hasKitchen': false,
        'hasSecurity': false,
        'images': const <String>[],
        'amenities': amenities,
        'nearbyUniversities': _nearbyUniversities,
        'transportLinks': _transportLinks,
        'houseRules': _houseRules,
        'sourceType': 'LANDLORD',
        'sourceOwnerId': userId,
        'availableFrom': DateTime.now().toIso8601String(),
        if (_latitude != null) 'latitude': _latitude,
        if (_longitude != null) 'longitude': _longitude,
      };

      final created = await ListingsApi.createAccommodation(accommodationData);

      // Photos are uploaded after the listing exists; a failed photo never loses the listing.
      var failedUploads = 0;
      for (var i = 0; i < _images.length; i++) {
        if (mounted) {
          setState(() => _uploadStatus =
              'Uploading photo ${i + 1} of ${_images.length}...');
        }
        try {
          await ListingsApi.uploadAccommodationImage(
            accommodationId: created.id,
            bytes: _images[i].bytes,
            filename: _images[i].name,
          );
        } catch (_) {
          failedUploads++;
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failedUploads == 0
                ? 'Accommodation listed successfully!'
                : 'Accommodation listed, but $failedUploads of ${_images.length} photos could not be uploaded.'),
            backgroundColor: failedUploads == 0 ? Colors.green : Colors.orange,
          ),
        );
        context.go('/accommodations');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _uploadStatus = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create a listing'),
      ),
      body: MarketWidth(
          maxWidth: 760,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Basic Information
                const MarketHeading(
                    kicker: 'PROPERTY WORKSPACE',
                    title: 'Tell us about the property',
                    detail:
                        'Start with the essentials, then add clear photos and pricing.'),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Title *',
                    hintText: 'e.g., Student House near Wits',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Title is required' : null,
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description *',
                    hintText: 'Describe your accommodation...',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 4,
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Description is required' : null,
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: _selectedAccommodationType,
                  decoration: const InputDecoration(
                    labelText: 'Accommodation Type *',
                    border: OutlineInputBorder(),
                  ),
                  items: _accommodationTypes.map((type) {
                    return DropdownMenuItem(
                      value: type['value'],
                      child: Text(type['label']!),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedAccommodationType = value);
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Advertise rooms in a shared home'),
                  subtitle: const Text('Show this listing in Find a room.'),
                  value: _isShared,
                  onChanged: (value) => setState(() => _isShared = value),
                ),
                const SizedBox(height: 24),

                // Location
                const Text(
                  'Location',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),

                LocationAutocompleteField(
                  controller: _addressController,
                  labelText: 'Street Address *',
                  hintText: 'Start typing your address...',
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Address is required' : null,
                  onPlaceSelected: _onAddressSelected,
                ),
                const SizedBox(height: 4),
                if (_isResolvingLocation)
                  const Text('Resolving exact location...',
                      style: TextStyle(color: Colors.grey, fontSize: 12))
                else if (_latitude != null && _longitude != null)
                  const Text('✓ Exact location captured',
                      style: TextStyle(color: Colors.green, fontSize: 12))
                else
                  const Text(
                    'Select an address from the suggestions to save its exact location for map/distance search.',
                    style: TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _areaController,
                  decoration: const InputDecoration(
                    labelText: 'Area/Suburb *',
                    hintText: 'e.g., Melville, Observatory',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Area is required' : null,
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _cityController,
                  decoration: const InputDecoration(
                    labelText: 'City *',
                    hintText: 'e.g., Johannesburg, Cape Town',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'City is required' : null,
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: _selectedProvince,
                  decoration: const InputDecoration(
                    labelText: 'Province *',
                    border: OutlineInputBorder(),
                  ),
                  items: _provinces.map((province) {
                    return DropdownMenuItem(
                      value: province,
                      child: Text(province),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedProvince = value);
                    }
                  },
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _postalCodeController,
                  decoration: const InputDecoration(
                    labelText: 'Postal Code *',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) =>
                      value?.isEmpty ?? true ? 'Postal code is required' : null,
                ),
                const SizedBox(height: 24),

                // Pricing
                const Text(
                  'Pricing',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _monthlyRentController,
                  decoration: const InputDecoration(
                    labelText: 'Monthly Rent (R) *',
                    border: OutlineInputBorder(),
                    prefixText: 'R ',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) => value?.isEmpty ?? true
                      ? 'Monthly rent is required'
                      : null,
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _depositController,
                  decoration: const InputDecoration(
                    labelText: 'Security Deposit (R)',
                    border: OutlineInputBorder(),
                    prefixText: 'R ',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 24),

                // Room Details
                const Text(
                  'Room Details',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _totalRoomsController,
                        decoration: const InputDecoration(
                          labelText: 'Total Rooms *',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        validator: (value) => value?.isEmpty ?? true
                            ? 'Total rooms is required'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextFormField(
                        controller: _availableRoomsController,
                        decoration: const InputDecoration(
                          labelText: 'Available *',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        validator: (value) => value?.isEmpty ?? true
                            ? 'Available rooms is required'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextFormField(
                        controller: _bathroomsController,
                        decoration: const InputDecoration(
                          labelText: 'Bathrooms *',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        validator: (value) => value?.isEmpty ?? true
                            ? 'Bathrooms is required'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Amenities
                const Text(
                  'Amenities & Features',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),

                SwitchListTile(
                  title: const Text('WiFi'),
                  value: _hasWifi,
                  onChanged: (value) => setState(() => _hasWifi = value),
                ),
                SwitchListTile(
                  title: const Text('Parking'),
                  value: _hasParking,
                  onChanged: (value) => setState(() => _hasParking = value),
                ),
                SwitchListTile(
                  title: const Text('Pets Allowed'),
                  value: _petsAllowed,
                  onChanged: (value) => setState(() => _petsAllowed = value),
                ),
                const SizedBox(height: 24),

                // Photos
                const Text(
                  'Photos',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Add up to $_maxImages photos (JPEG, PNG or WebP, max 5 MB each).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (_images.isNotEmpty) ...[
                  SizedBox(
                    height: 100,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _images.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) => Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _images[index].bytes,
                              width: 100,
                              height: 100,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: InkWell(
                              onTap: _isSubmitting
                                  ? null
                                  : () =>
                                      setState(() => _images.removeAt(index)),
                              child: const CircleAvatar(
                                radius: 12,
                                backgroundColor: Colors.black54,
                                child: Icon(Icons.close,
                                    size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _isSubmitting || _images.length >= _maxImages
                        ? null
                        : _pickImages,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(_images.isEmpty
                        ? 'Add photos'
                        : 'Add more (${_images.length}/$_maxImages)'),
                  ),
                ),
                const SizedBox(height: 32),

                // Submit Button
                ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitListing,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isSubmitting
                      ? const CircularProgressIndicator()
                      : const Text(
                          'List Accommodation',
                          style: TextStyle(fontSize: 16),
                        ),
                ),
                if (_uploadStatus != null) ...[
                  const SizedBox(height: 12),
                  Text(_uploadStatus!, textAlign: TextAlign.center),
                ],
              ],
            ),
          )),
    );
  }
}
