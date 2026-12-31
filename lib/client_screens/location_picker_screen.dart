import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../widgets/widgets.dart';
import 'location_helper.dart';

class LocationPickerScreen extends StatefulWidget {
  final String initialLocation;
  final double? initialLat;
  final double? initialLng;

  const LocationPickerScreen({
    super.key,
    this.initialLocation = '',
    this.initialLat,
    this.initialLng,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _mapController = MapController();
  late final TextEditingController _labelCtrl =
      TextEditingController(text: widget.initialLocation);
  late LatLng _selected;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialLat != null && widget.initialLng != null) {
      _selected = LatLng(widget.initialLat!, widget.initialLng!);
    } else {
      _selected = coordsForCity(widget.initialLocation) ?? kDefaultMapCenter;
    }
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _moveTo(LatLng point, {String? label, double zoom = 13}) {
    setState(() {
      _selected = point;
      if (label != null && label.isNotEmpty) {
        _labelCtrl.text = label;
      }
    });
    _mapController.move(point, zoom);
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final pos = await tryGetCurrentLatLng();
      if (!mounted) return;
      if (pos == null) {
        showAppToast(
          context,
          'Location unavailable. Enable GPS & allow location permission, or tap on the map.',
        );
        return;
      }
      final city = nearestCityName(pos);
      _moveTo(
        pos,
        label: _labelCtrl.text.trim().isEmpty ? city : _labelCtrl.text.trim(),
        zoom: 14,
      );
      showAppToast(context, 'Current location selected.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _confirm() {
    final label = _labelCtrl.text.trim().isNotEmpty
        ? _labelCtrl.text.trim()
        : nearestCityName(_selected);
    Navigator.pop(context, <String, String>{
      'location': label,
      'lat': _selected.latitude.toStringAsFixed(6),
      'lng': _selected.longitude.toStringAsFixed(6),
    });
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Pick Task Location', actions: [
        IconButton(
          tooltip: 'Use my GPS location',
          onPressed: _locating ? null : _useCurrentLocation,
          icon: _locating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: kGreen),
                )
              : const Icon(Icons.my_location, color: kGreen),
        ),
      ]),
      body: SafeArea(
        child: Column(
          children: [
            // Quick city chips
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              color: kCard,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: kQuickCities.map((city) {
                    final selected = _labelCtrl.text.trim().toLowerCase() == city.toLowerCase();
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SelectChip(
                        label: city,
                        selected: selected,
                        onTap: () {
                          final coords = coordsForCity(city);
                          if (coords != null) _moveTo(coords, label: city, zoom: 12);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            // Interactive OpenStreetMap
            Expanded(
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _selected,
                      initialZoom: 12,
                      onTap: (_, point) {
                        setState(() {
                          _selected = point;
                          if (_labelCtrl.text.trim().isEmpty) {
                            _labelCtrl.text = nearestCityName(point);
                          }
                        });
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.kaam.app',
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _selected,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.location_pin,
                              color: Color(0xFFD64545),
                              size: 42,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: kCard.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: kBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.touch_app_outlined, size: 16, color: kGreen),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Tap anywhere on the map to move the pin (${_selected.latitude.toStringAsFixed(4)}, ${_selected.longitude.toStringAsFixed(4)})',
                              style: TextStyle(fontSize: 11, color: kDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Address label + Confirm
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kCard,
                border: Border(top: BorderSide(color: kBorder)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppTextField(
                    label: 'Area / Address Label',
                    hint: 'e.g. Gulberg III, Lahore',
                    controller: _labelCtrl,
                  ),
                  const SizedBox(height: 12),
                  PrimaryButton(
                    text: 'Confirm Location',
                    onPressed: _confirm,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
