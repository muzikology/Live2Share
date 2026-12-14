import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/services/api_service.dart' as api;
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/dio_api_service.dart';
import '../../../../core/widgets/location_autocomplete_field.dart';

class ListAccommodationPage extends ConsumerStatefulWidget {
  const ListAccommodationPage({super.key});

  @override
  ConsumerState<ListAccommodationPage> createState() => _ListAccommodationPageState();
}

class _ListAccommodationPageState extends ConsumerState<ListAccommodationPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _areaController = TextEditingController();
  final _priceController = TextEditingController();
  final _availableRoomsController = TextEditingController();
  final _locationController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _totalRoomsController = TextEditingController();
  final _bathroomsController = TextEditingController();

  String? _selectedProvince;
  String? _selectedType;
  bool _isLoading = false;

  // Amenities
  bool _hasWifi = false;
  bool _hasParking = false;
  bool _hasLaundry = false;
  bool _hasKitchen = false;
  bool _hasSecurity = false;
  bool _hasFurniture = false;

  final List<String> _provinces = [
    'Gauteng',
    'Western Cape',
    'KwaZulu-Natal',
    'Eastern Cape',
    'Free State',
    'Limpopo',
    'Mpumalanga',
    'North West',
    'Northern Cape',
  ];

  final List<String> _accommodationTypes = [
    'house',
    'apartment',
    'commune',
    'backyard_room',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _areaController.dispose();
    _priceController.dispose();
    _availableRoomsController.dispose();
    _locationController.dispose();
    _postalCodeController.dispose();
    _totalRoomsController.dispose();
    _bathroomsController.dispose();
    super.dispose();
  }

  String _getTypeDisplay(String type) {
    switch (type) {
      case 'house':
        return 'House';
      case 'apartment':
        return 'Apartment';
      case 'commune':
        return 'Commune';
      case 'backyard_room':
        return 'Backyard Room';
      default:
        return type;
    }
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // Get current user from auth
      final apiService = ref.read(apiServiceProvider);
      final authService = AuthService(apiService.dio);
      final currentUser = await authService.getCurrentUser();
      
      if (currentUser == null) {
        throw Exception('Please log in to list an accommodation');
      }

      // Check if user is a landlord
      if (currentUser['userType'] != 'landlord') {
        throw Exception('Only landlords can list accommodations. Please create a landlord account.');
      }

      final amenities = <String>[];
      if (_hasWifi) amenities.add('WiFi');
      if (_hasParking) amenities.add('Parking');
      if (_hasLaundry) amenities.add('Laundry');
      if (_hasKitchen) amenities.add('Kitchen');
      if (_hasSecurity) amenities.add('Security');
      if (_hasFurniture) amenities.add('Furniture');

      final data = {
        'title': _titleController.text,
        'description': _descriptionController.text,
        'accommodationType': _selectedType,
        'address': _addressController.text,
        'city': _cityController.text,
        'area': _areaController.text,
        'province': _selectedProvince,
        'postalCode': _postalCodeController.text,
        'monthlyRent': double.parse(_priceController.text),
        'totalRooms': int.parse(_totalRoomsController.text),
        'availableRooms': int.parse(_availableRoomsController.text),
        'bathrooms': int.parse(_bathroomsController.text),
        'hasWifi': _hasWifi,
        'hasParking': _hasParking,
        'hasLaundry': _hasLaundry,
        'hasKitchen': _hasKitchen,
        'hasSecurity': _hasSecurity,
        'furnished': _hasFurniture,
        'amenities': amenities,
      };

      await api.ApiService.createAccommodation(data);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Accommodation listed successfully!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
        // Navigate to accommodations page and invalidate cache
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
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/'),
          icon: Icon(
            Icons.home_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          tooltip: 'Home',
        ),
        title: const Text('List Your Accommodation'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Title
                    TextFormField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Title (minimum 10 characters)',
                        hintText: 'e.g., Spacious 2-Bedroom Apartment',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a title';
                        }
                        if (value.length < 10) {
                          return 'Title must be at least 10 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Description
                    TextFormField(
                      controller: _descriptionController,
                      decoration: const InputDecoration(
                        labelText: 'Description (minimum 50 characters)',
                        hintText: 'Describe your accommodation...',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 4,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a description';
                        }
                        if (value.length < 50) {
                          return 'Description must be at least 50 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Type
                    DropdownButtonFormField<String>(
                      value: _selectedType,
                      decoration: const InputDecoration(
                        labelText: 'Accommodation Type',
                        border: OutlineInputBorder(),
                      ),
                      items: _accommodationTypes.map((type) {
                        return DropdownMenuItem(
                          value: type,
                          child: Text(_getTypeDisplay(type)),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedType = value;
                        });
                      },
                      validator: (value) {
                        if (value == null) {
                          return 'Please select a type';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Location Autocomplete
                    LocationAutocompleteField(
                      controller: _locationController,
                      onPlaceSelected: (prediction) {
                        if (prediction != null) {
                          // Parse location string like "Melville, Johannesburg, South Africa"
                          final parts = prediction.description.split(',').map((e) => e.trim()).toList();
                          if (parts.length >= 2) {
                            setState(() {
                              _areaController.text = parts[0]; // Melville
                              _cityController.text = parts[1]; // Johannesburg
                            });
                          }
                        }
                      },
                      hintText: 'Search for area/city...',
                    ),
                    const SizedBox(height: 16),

                    // Address
                    TextFormField(
                      controller: _addressController,
                      decoration: const InputDecoration(
                        labelText: 'Street Address',
                        hintText: 'e.g., 123 Main Road',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter an address';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Area
                    TextFormField(
                      controller: _areaController,
                      decoration: const InputDecoration(
                        labelText: 'Area',
                        hintText: 'e.g., Melville',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter an area';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // City
                    TextFormField(
                      controller: _cityController,
                      decoration: const InputDecoration(
                        labelText: 'City',
                        hintText: 'e.g., Johannesburg',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a city';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Province
                    DropdownButtonFormField<String>(
                      value: _selectedProvince,
                      decoration: const InputDecoration(
                        labelText: 'Province',
                        border: OutlineInputBorder(),
                      ),
                      items: _provinces.map((province) {
                        return DropdownMenuItem(
                          value: province,
                          child: Text(province),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedProvince = value;
                        });
                      },
                      validator: (value) {
                        if (value == null) {
                          return 'Please select a province';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Postal Code
                    TextFormField(
                      controller: _postalCodeController,
                      decoration: const InputDecoration(
                        labelText: 'Postal Code',
                        hintText: 'e.g., 2196',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a postal code';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Price
                    TextFormField(
                      controller: _priceController,
                      decoration: const InputDecoration(
                        labelText: 'Price (R per month)',
                        hintText: 'e.g., 5000',
                        border: OutlineInputBorder(),
                        prefixText: 'R ',
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a price';
                        }
                        if (double.tryParse(value) == null) {
                          return 'Please enter a valid number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Total Rooms
                    TextFormField(
                      controller: _totalRoomsController,
                      decoration: const InputDecoration(
                        labelText: 'Total Rooms',
                        hintText: 'e.g., 3',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter total number of rooms';
                        }
                        if (int.tryParse(value) == null) {
                          return 'Please enter a valid number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Available Rooms
                    TextFormField(
                      controller: _availableRoomsController,
                      decoration: const InputDecoration(
                        labelText: 'Available Rooms',
                        hintText: 'e.g., 2',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter number of available rooms';
                        }
                        if (int.tryParse(value) == null) {
                          return 'Please enter a valid number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Bathrooms
                    TextFormField(
                      controller: _bathroomsController,
                      decoration: const InputDecoration(
                        labelText: 'Bathrooms',
                        hintText: 'e.g., 2',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter number of bathrooms';
                        }
                        if (int.tryParse(value) == null) {
                          return 'Please enter a valid number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    // Amenities Section
                    const Text(
                      'Amenities',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    
                    SwitchListTile(
                      title: const Text('WiFi'),
                      value: _hasWifi,
                      onChanged: (value) {
                        setState(() {
                          _hasWifi = value;
                        });
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Parking'),
                      value: _hasParking,
                      onChanged: (value) {
                        setState(() {
                          _hasParking = value;
                        });
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Laundry'),
                      value: _hasLaundry,
                      onChanged: (value) {
                        setState(() {
                          _hasLaundry = value;
                        });
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Kitchen'),
                      value: _hasKitchen,
                      onChanged: (value) {
                        setState(() {
                          _hasKitchen = value;
                        });
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Security'),
                      value: _hasSecurity,
                      onChanged: (value) {
                        setState(() {
                          _hasSecurity = value;
                        });
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Furniture'),
                      value: _hasFurniture,
                      onChanged: (value) {
                        setState(() {
                          _hasFurniture = value;
                        });
                      },
                    ),
                    const SizedBox(height: 24),

                    // Submit Button
                    ElevatedButton(
                      onPressed: _isLoading ? null : _submitForm,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: const Text(
                        'List Accommodation',
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
