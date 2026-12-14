import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class PlacesService {
  final Dio _dio;
  // Provide at build time with: flutter build <target> --dart-define=GOOGLE_PLACES_API_KEY=your_key_here
  static const String _apiKey = String.fromEnvironment('GOOGLE_PLACES_API_KEY');

  PlacesService(this._dio);

  /// Get place predictions based on user input
  Future<List<PlacePrediction>> getPlacePredictions(String input) async {
    if (input.isEmpty) return [];
    if (_apiKey.isEmpty) {
      debugPrint('GOOGLE_PLACES_API_KEY is not configured; skipping place lookup');
      return [];
    }

    try {
      debugPrint('Fetching predictions for: $input');
      
      // Using New Places API (Text Search)
      final response = await _dio.post(
        'https://places.googleapis.com/v1/places:autocomplete',
        data: {
          'input': input,
          'includedRegionCodes': ['ZA'],  // Restrict to South Africa only
          'languageCode': 'en'
        },
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': _apiKey,
          },
        ),
      );

      debugPrint('Places API response: ${response.statusCode}');
      if (response.statusCode == 200 && response.data['suggestions'] != null) {
        final predictions = (response.data['suggestions'] as List)
            .map((s) {
              final placePrediction = s['placePrediction'];
              if (placePrediction != null) {
                return PlacePrediction(
                  placeId: placePrediction['placeId'] ?? '',
                  description: placePrediction['text']?['text'] ?? '',
                  mainText: placePrediction['structuredFormat']?['mainText']?['text'],
                  secondaryText: placePrediction['structuredFormat']?['secondaryText']?['text'],
                );
              }
              return null;
            })
            .whereType<PlacePrediction>()
            .toList();
        debugPrint('Found ${predictions.length} predictions');
        return predictions;
      } else {
        debugPrint('Places API error: ${response.data}');
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching place predictions: $e');
      return [];
    }
  }

  /// Get place details by place ID
  Future<PlaceDetails?> getPlaceDetails(String placeId) async {
    if (_apiKey.isEmpty) {
      debugPrint('GOOGLE_PLACES_API_KEY is not configured; skipping place details lookup');
      return null;
    }

    try {
      final response = await _dio.get(
        'https://maps.googleapis.com/maps/api/place/details/json',
        queryParameters: {
          'place_id': placeId,
          'key': _apiKey,
          'fields': 'name,formatted_address,geometry',
        },
      );

      if (response.data['status'] == 'OK') {
        return PlaceDetails.fromJson(response.data['result']);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching place details: $e');
      return null;
    }
  }
}

class PlacePrediction {
  final String placeId;
  final String description;
  final String? mainText;
  final String? secondaryText;

  PlacePrediction({
    required this.placeId,
    required this.description,
    this.mainText,
    this.secondaryText,
  });

  factory PlacePrediction.fromJson(Map<String, dynamic> json) {
    return PlacePrediction(
      placeId: json['place_id'],
      description: json['description'],
      mainText: json['structured_formatting']?['main_text'],
      secondaryText: json['structured_formatting']?['secondary_text'],
    );
  }
}

class PlaceDetails {
  final String name;
  final String formattedAddress;
  final double latitude;
  final double longitude;

  PlaceDetails({
    required this.name,
    required this.formattedAddress,
    required this.latitude,
    required this.longitude,
  });

  factory PlaceDetails.fromJson(Map<String, dynamic> json) {
    final location = json['geometry']['location'];
    return PlaceDetails(
      name: json['name'],
      formattedAddress: json['formatted_address'],
      latitude: location['lat'],
      longitude: location['lng'],
    );
  }
}
