import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum AddressLocationFailure { denied, unavailable }

class AddressLocationService {
  Future<LatLng> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw AddressLocationFailure.unavailable;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw AddressLocationFailure.denied;
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(
              accuracy: LocationAccuracy.high,
              forceLocationManager: true,
              timeLimit: const Duration(seconds: 12),
            )
          : const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 12),
            ),
    );
    return LatLng(position.latitude, position.longitude);
  }
}

final addressLocationProvider = Provider<AddressLocationService>(
  (_) => AddressLocationService(),
);
