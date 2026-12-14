import 'package:flutter/material.dart';
import 'package:live2share/core/services/places_service.dart';
import 'package:dio/dio.dart';
import 'dart:async';

class LocationAutocompleteField extends StatefulWidget {
  final TextEditingController controller;
  final Function(PlacePrediction?)? onPlaceSelected;
  final String? hintText;
  final String? labelText;
  final String? Function(String?)? validator;

  const LocationAutocompleteField({
    super.key,
    required this.controller,
    this.onPlaceSelected,
    this.hintText,
    this.labelText,
    this.validator,
  });

  @override
  State<LocationAutocompleteField> createState() => _LocationAutocompleteFieldState();
}

class _LocationAutocompleteFieldState extends State<LocationAutocompleteField> {
  late final PlacesService _placesService;
  List<PlacePrediction> _predictions = [];
  bool _isLoading = false;
  Timer? _debounce;
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;

  @override
  void initState() {
    super.initState();
    // Create a separate Dio instance for external API calls (Google Places)
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ));
    _placesService = PlacesService(dio);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _onSearchChanged(String value) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    
    if (value.isEmpty) {
      setState(() {
        _predictions = [];
        _isLoading = false;
      });
      _removeOverlay();
      return;
    }

    setState(() => _isLoading = true);

    _debounce = Timer(const Duration(milliseconds: 500), () async {
      final predictions = await _placesService.getPlacePredictions(value);
      if (mounted) {
        setState(() {
          _predictions = predictions;
          _isLoading = false;
        });
        if (predictions.isNotEmpty) {
          _showOverlay();
        } else {
          _removeOverlay();
        }
      }
    });
  }

  void _showOverlay() {
    _removeOverlay();

    final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
    final size = renderBox?.size;

    _overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        width: size?.width ?? 300,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 60),
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: _predictions.length,
                itemBuilder: (context, index) {
                  final prediction = _predictions[index];
                  return ListTile(
                    leading: const Icon(Icons.location_on, color: Colors.blue),
                    title: Text(
                      prediction.mainText ?? prediction.description,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: prediction.secondaryText != null
                        ? Text(prediction.secondaryText!)
                        : null,
                    onTap: () {
                      widget.controller.text = prediction.description;
                      widget.onPlaceSelected?.call(prediction);
                      _removeOverlay();
                      setState(() => _predictions = []);
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: TextFormField(
        controller: widget.controller,
        validator: widget.validator,
        decoration: InputDecoration(
          labelText: widget.labelText ?? 'Location',
          hintText: widget.hintText ?? 'e.g., Cape Town, Rosebank',
          prefixIcon: const Icon(Icons.location_on),
          suffixIcon: _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : widget.controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        widget.controller.clear();
                        _removeOverlay();
                        setState(() => _predictions = []);
                        widget.onPlaceSelected?.call(null);
                      },
                    )
                  : null,
        ),
        onChanged: _onSearchChanged,
        onTap: () {
          if (_predictions.isNotEmpty) {
            _showOverlay();
          }
        },
      ),
    );
  }
}
