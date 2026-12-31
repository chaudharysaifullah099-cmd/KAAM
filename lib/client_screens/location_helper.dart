import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Approximate center coordinates for common cities in Pakistan.
/// Used as a reliable fallback when exact GPS coordinates are not stored on a
/// worker profile or task.
const Map<String, LatLng> kCityCoordinates = {
  'lahore': LatLng(31.5204, 74.3587),
  'karachi': LatLng(24.8607, 67.0011),
  'islamabad': LatLng(33.6844, 73.0479),
  'rawalpindi': LatLng(33.5651, 73.0169),
  'faisalabad': LatLng(31.4504, 73.1350),
  'multan': LatLng(30.1575, 71.5249),
  'sahiwal': LatLng(30.6682, 73.1114),
  'peshawar': LatLng(34.0151, 71.5249),
  'quetta': LatLng(30.1798, 66.9750),
  'gujranwala': LatLng(32.1877, 74.1945),
  'sialkot': LatLng(32.4945, 74.5229),
  'hyderabad': LatLng(25.3960, 68.3578),
  'bahawalpur': LatLng(29.3956, 71.6836),
  'sargodha': LatLng(32.0836, 72.6711),
  'abbottabad': LatLng(34.1688, 73.2215),
  'okara': LatLng(30.8081, 73.4458),
};

const List<String> kQuickCities = [
  'Lahore',
  'Karachi',
  'Islamabad',
  'Rawalpindi',
  'Faisalabad',
  'Multan',
  'Sahiwal',
  'Peshawar',
  'Quetta',
];

const LatLng kDefaultMapCenter = LatLng(31.5204, 74.3587); // Lahore

LatLng? coordsForCity(String? city) {
  if (city == null) return null;
  final needle = city.trim().toLowerCase();
  if (needle.isEmpty) return null;
  if (kCityCoordinates.containsKey(needle)) return kCityCoordinates[needle];
  for (final entry in kCityCoordinates.entries) {
    if (needle.contains(entry.key) || entry.key.contains(needle)) {
      return entry.value;
    }
  }
  return null;
}

LatLng? coordsForWorker(Map<String, String> worker) {
  final lat = double.tryParse((worker['lat'] ?? '').trim());
  final lng = double.tryParse((worker['lng'] ?? '').trim());
  if (lat != null && lng != null && lat.abs() <= 90 && lng.abs() <= 180) {
    return LatLng(lat, lng);
  }
  return coordsForCity(worker['city']);
}

/// Returns distance in kilometers using the Haversine formula.
double distanceKmBetween(LatLng a, LatLng b) {
  const earthRadiusKm = 6371.0;
  final dLat = _toRad(b.latitude - a.latitude);
  final dLng = _toRad(b.longitude - a.longitude);
  final lat1 = _toRad(a.latitude);
  final lat2 = _toRad(b.latitude);
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  return earthRadiusKm * c;
}

double _toRad(double deg) => deg * (math.pi / 180.0);

String formatDistanceKm(double km) {
  if (km < 1) return '< 1 km away';
  if (km < 10) return '${km.toStringAsFixed(1)} km away';
  return '~${km.round()} km away';
}

String nearestCityName(LatLng point) {
  String best = 'Lahore';
  double bestDist = double.infinity;
  for (final entry in kCityCoordinates.entries) {
    final d = distanceKmBetween(point, entry.value);
    if (d < bestDist) {
      bestDist = d;
      best = entry.key[0].toUpperCase() + entry.key.substring(1);
    }
  }
  return best;
}

/// Safely attempts to fetch current device GPS position.
/// Returns `null` if services are disabled, permission is denied, or platform
/// does not support location.
Future<LatLng?> tryGetCurrentLatLng() async {
  try {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 8),
      ),
    );
    return LatLng(pos.latitude, pos.longitude);
  } catch (_) {
    return null;
  }
}

/// Computes a human-readable distance string from [origin] (or fallback city)
/// to [worker]. Returns `null` if neither coordinate can be resolved.
double? workerDistanceKm({
  required Map<String, String> worker,
  LatLng? originCoords,
  String? originCity,
}) {
  final origin = originCoords ?? coordsForCity(originCity);
  final target = coordsForWorker(worker);
  if (origin == null || target == null) return null;
  return distanceKmBetween(origin, target);
}
