import 'package:flutter/material.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';
import '../widgets/available_rooms_section.dart';
import '../widgets/accommodation_card.dart';
import 'package:live2share/core/storage/token_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:live2share/core/models/models.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../reviews/presentation/pages/reviews_page.dart';
import '../widgets/application_form_widget.dart';

class PropertyDetailsPage extends ConsumerStatefulWidget {
  final int accommodationId;

  const PropertyDetailsPage({
    super.key,
    required this.accommodationId,
  });

  @override
  ConsumerState<PropertyDetailsPage> createState() =>
      _PropertyDetailsPageState();
}

class _PropertyDetailsPageState extends ConsumerState<PropertyDetailsPage> {
  Accommodation? _accommodation;
  bool _isLoading = true;
  bool _isFavorite = false;
  bool _savingFavorite = false;
  int _photoIndex = 0;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadAccommodation();
  }

  Future<void> _loadAccommodation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final apiService = ref.read(apiServiceProvider);
      final response =
          await apiService.dio.get('/accommodations/${widget.accommodationId}');
      if (!mounted) return;
      setState(() {
        _accommodation = Accommodation.fromJson(response.data);
        _isFavorite = _accommodation?.isFavorite ?? false;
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

  Future<void> _toggleFavorite() async {
    if (!TokenStore.instance.hasToken) {
      context.push('/login');
      return;
    }
    setState(() => _savingFavorite = true);
    try {
      final apiService = ref.read(apiServiceProvider);
      final response = await apiService.dio.post(
        '/accommodations/${widget.accommodationId}/favorite',
      );
      if (!mounted) return;
      setState(() {
        _isFavorite = response.data['isFavorite'];
      });
      ref.invalidate(savedListingsProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                _isFavorite ? 'Property saved' : 'Property removed from saved'),
            duration: const Duration(seconds: 2),
          ),
        );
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
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  void _contactLandlord() {
    if (_accommodation?.landlord != null) {
      context.push('/messages/conversation/${_accommodation!.landlord!.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(_errorMessage!),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadAccommodation,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_accommodation == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Accommodation not found')),
      );
    }

    final accommodation = _accommodation!;
    final scheme = Theme.of(context).colorScheme;
    final photos = accommodation.images ?? const <String>[];

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // Image Gallery
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            leading: IconButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/accommodations');
                }
              },
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(fit: StackFit.expand, children: [
                if (photos.isEmpty)
                  const MarketPhoto()
                else
                  PageView.builder(
                    itemCount: photos.length,
                    onPageChanged: (index) =>
                        setState(() => _photoIndex = index),
                    itemBuilder: (context, index) =>
                        MarketPhoto(url: photos[index]),
                  ),
                if (photos.length > 1)
                  Positioned(
                      bottom: 16,
                      right: 16,
                      child: Chip(
                        label: Text(
                            '${_photoIndex + 1} of ${photos.length} photos'),
                      )),
              ]),
            ),
            actions: [
              IconButton(
                onPressed: _savingFavorite ? null : _toggleFavorite,
                tooltip: _isFavorite
                    ? 'Remove from saved properties'
                    : 'Save property',
                icon: Icon(
                  _isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: _isFavorite ? scheme.error : null,
                ),
              ),
              IconButton(
                onPressed: () {
                  // Share functionality
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Share feature coming soon')),
                  );
                },
                icon: const Icon(Icons.share),
              ),
            ],
          ),

          // Content
          SliverToBoxAdapter(
            child: MarketWidth(
                maxWidth: 800,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title and Price
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          MarketHeading(
                              title: accommodation.title,
                              kicker: accommodation.isForSale
                                  ? 'FOR SALE'
                                  : accommodation.isShared
                                      ? 'SHARED ACCOMMODATION'
                                      : 'FOR RENT'),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              accommodation.priceDisplay,
                              style: TextStyle(
                                color: scheme.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Location
                      Row(
                        children: [
                          const Icon(Icons.location_on,
                              size: 20, color: Colors.grey),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              accommodation.locationDisplay,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(
                                    color: Colors.grey[700],
                                  ),
                            ),
                          ),
                          if (accommodation.distance != null) ...[
                            const SizedBox(width: 8),
                            Chip(
                              label: Text('${accommodation.distance} km away'),
                              backgroundColor: Colors.blue[50],
                              labelStyle: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Quick Info Cards
                      Row(
                        children: [
                          _buildInfoCard(
                            context,
                            Icons.bed,
                            '${accommodation.availableRooms}',
                            'Rooms',
                          ),
                          const SizedBox(width: 12),
                          _buildInfoCard(
                            context,
                            Icons.bathroom,
                            '${accommodation.bathrooms}',
                            'Baths',
                          ),
                          const SizedBox(width: 12),
                          _buildInfoCard(
                            context,
                            Icons.home,
                            accommodation.accommodationType,
                            'Type',
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Description
                      Text(
                        'Description',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        accommodation.description,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 24),

                      // Amenities
                      if (accommodation.amenities != null &&
                          accommodation.amenities!.isNotEmpty) ...[
                        Text(
                          'Amenities',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (accommodation.hasWifi)
                              _buildAmenityChip('WiFi', Icons.wifi),
                            if (accommodation.hasParking)
                              _buildAmenityChip('Parking', Icons.local_parking),
                            if (accommodation.hasLaundry)
                              _buildAmenityChip(
                                  'Laundry', Icons.local_laundry_service),
                            if (accommodation.hasSecurity)
                              _buildAmenityChip('Security', Icons.security),
                            if (accommodation.furnished)
                              _buildAmenityChip('Furnished', Icons.chair),
                            if (accommodation.petsAllowed)
                              _buildAmenityChip('Pets Allowed', Icons.pets),
                            ...accommodation.amenities!.map((amenity) =>
                                _buildAmenityChip(amenity, Icons.check_circle)),
                          ],
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Nearby Universities
                      if (accommodation.nearbyUniversities != null &&
                          accommodation.nearbyUniversities!.isNotEmpty) ...[
                        Text(
                          'Nearby Universities',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        const SizedBox(height: 12),
                        ...accommodation.nearbyUniversities!
                            .map((uni) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.school,
                                          size: 20, color: Colors.blue),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(uni)),
                                    ],
                                  ),
                                )),
                        const SizedBox(height: 24),
                      ],

                      // Reviews Section
                      Text(
                        'Reviews',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ReviewsPage(
                                  accommodationId: accommodation.id,
                                  accommodationName: accommodation.title,
                                ),
                              ),
                            );
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Icon(Icons.star, color: Colors.amber, size: 28),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'View all reviews',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'See what tenants are saying',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right, color: Colors.grey),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Current Roommates
                      if (accommodation.currentRoommates != null &&
                          accommodation.currentRoommates!.isNotEmpty) ...[
                        Text(
                          'Current Residents (${accommodation.currentRoommates!.length})',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        const SizedBox(height: 12),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: accommodation.currentRoommates!.length,
                          itemBuilder: (context, index) {
                            final roommate =
                                accommodation.currentRoommates![index];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ExpansionTile(
                                leading: CircleAvatar(
                                  backgroundImage:
                                      roommate.user.profileImage != null
                                          ? CachedNetworkImageProvider(
                                              roommate.user.profileImage!)
                                          : null,
                                  child: roommate.user.profileImage == null
                                      ? Text(roommate.user.firstName.isNotEmpty
                                          ? roommate.user.firstName[0]
                                          : '?')
                                      : null,
                                ),
                                title: Row(
                                  children: [
                                    Text(roommate.user.fullName),
                                    if (roommate.user.isVerified) ...[
                                      const SizedBox(width: 4),
                                      const Icon(Icons.verified,
                                          size: 16, color: Colors.blue),
                                    ],
                                  ],
                                ),
                                subtitle: Text(
                                  roommate.user.university ?? 'Student',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (roommate.user.bio != null) ...[
                                          Text(
                                            'About',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(roommate.user.bio!),
                                          const SizedBox(height: 12),
                                        ],
                                        if (roommate.user.studyField !=
                                            null) ...[
                                          Row(
                                            children: [
                                              const Icon(Icons.school,
                                                  size: 16),
                                              const SizedBox(width: 8),
                                              Text(
                                                  '${roommate.user.studyField} - Year ${roommate.user.yearOfStudy ?? "N/A"}'),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                        ],
                                        if (roommate.user.lifestyle != null &&
                                            roommate.user.lifestyle!
                                                .isNotEmpty) ...[
                                          Text(
                                            'Lifestyle',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 4,
                                            children: roommate.user.lifestyle!
                                                .map((l) => Chip(
                                                      label: Text(l,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize:
                                                                      11)),
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                    ))
                                                .toList(),
                                          ),
                                          const SizedBox(height: 8),
                                        ],
                                        if (roommate.user.hobbies != null &&
                                            roommate
                                                .user.hobbies!.isNotEmpty) ...[
                                          Text(
                                            'Hobbies',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 4,
                                            children: roommate.user.hobbies!
                                                .map((h) => Chip(
                                                      label: Text(h,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize:
                                                                      11)),
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                    ))
                                                .toList(),
                                          ),
                                          const SizedBox(height: 8),
                                        ],
                                        Row(
                                          children: [
                                            if (roommate.user.sleepSchedule !=
                                                null)
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Text('Sleep',
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight
                                                                    .bold)),
                                                    Text(
                                                        roommate.user
                                                            .sleepSchedule!,
                                                        style: const TextStyle(
                                                            fontSize: 12)),
                                                  ],
                                                ),
                                              ),
                                            if (roommate
                                                    .user.cleanlinessLevel !=
                                                null)
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Text('Cleanliness',
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight
                                                                    .bold)),
                                                    Text(
                                                        '${roommate.user.cleanlinessLevel}/10',
                                                        style: const TextStyle(
                                                            fontSize: 12)),
                                                  ],
                                                ),
                                              ),
                                            if (roommate.user.noiseLevel !=
                                                null)
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Text('Noise',
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight
                                                                    .bold)),
                                                    Text(
                                                        '${roommate.user.noiseLevel}/10',
                                                        style: const TextStyle(
                                                            fontSize: 12)),
                                                  ],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Landlord Info
                      if (accommodation.landlord != null) ...[
                        Text(
                          'Listed By',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        const SizedBox(height: 12),
                        Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundImage:
                                  accommodation.landlord!.profileImage != null
                                      ? CachedNetworkImageProvider(
                                          accommodation.landlord!.profileImage!)
                                      : null,
                              child:
                                  accommodation.landlord!.profileImage == null
                                      ? Text(accommodation
                                              .landlord!.firstName.isNotEmpty
                                          ? accommodation.landlord!.firstName[0]
                                          : '?')
                                      : null,
                            ),
                            title: Row(
                              children: [
                                Text(accommodation.landlord!.fullName),
                                if (accommodation.landlord!.isVerified) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.verified,
                                      size: 16, color: Colors.blue),
                                ],
                              ],
                            ),
                            subtitle: Text(accommodation.landlord!.isVerified
                                ? 'Verified advertiser'
                                : 'Advertiser'),
                            trailing: IconButton(
                              icon: const Icon(Icons.message),
                              onPressed: _contactLandlord,
                            ),
                          ),
                        ),
                        if (!accommodation.isForSale &&
                            accommodation.availableRooms > 0) ...[
                          const SizedBox(height: 24),
                          AvailableRoomsSection(
                              accommodationId: widget.accommodationId),
                        ],
                        const SizedBox(height: 32),
                      ],
                    ],
                  ),
                )),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _contactLandlord,
                  icon: const Icon(Icons.message),
                  label: const Text('Message'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
              if (!accommodation.isForSale) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (!TokenStore.instance.hasToken) {
                        context.push('/login');
                        return;
                      }
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        builder: (ctx) {
                          final scrollController = ScrollController();
                          return SizedBox(
                            height: MediaQuery.of(context).size.height * 0.85,
                            child: ApplicationFormWidget(
                              accommodationId: widget.accommodationId,
                              scrollController: scrollController,
                              onSuccess: () {},
                            ),
                          );
                        },
                      );
                    },
                    icon: const Icon(Icons.send),
                    label: const Text('Apply'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard(
      BuildContext context, IconData icon, String value, String label) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(icon, size: 32, color: Theme.of(context).primaryColor),
              const SizedBox(height: 8),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.grey[600],
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAmenityChip(String label, IconData icon) {
    return Chip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      backgroundColor: Colors.green[50],
    );
  }
}
