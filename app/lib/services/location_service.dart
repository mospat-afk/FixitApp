import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationAccess { granted, denied, deniedForever, serviceOff }

/// Wraps the phone's GPS. Foreground use only for customers; providers on a trip use an
/// Android foreground service (a visible notification) started by their tap on Accept.
class LocationService {
  Future<LocationAccess> status() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceOff;
    final p = await Geolocator.checkPermission();
    if (p == LocationPermission.deniedForever) return LocationAccess.deniedForever;
    if (p == LocationPermission.denied || p == LocationPermission.unableToDetermine) return LocationAccess.denied;
    return LocationAccess.granted;
  }

  /// Shows the system prompt if it has not been answered yet.
  Future<LocationAccess> request() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceOff;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.deniedForever) return LocationAccess.deniedForever;
    if (p == LocationPermission.denied || p == LocationPermission.unableToDetermine) return LocationAccess.denied;
    return LocationAccess.granted;
  }

  Future<void> openSettings() => Geolocator.openAppSettings();

  Future<Position?> current() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
    } catch (_) {
      return Geolocator.getLastKnownPosition();
    }
  }

  /// [trip]: frequent, precise updates that continue while the provider drives with the screen off.
  Stream<Position> watch({required bool trip}) {
    final LocationSettings settings;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: trip ? 10 : 50,
        intervalDuration: Duration(seconds: trip ? 4 : 15),
        foregroundNotificationConfig: trip
            ? const ForegroundNotificationConfig(
                notificationTitle: 'Sharing your location for this job',
                notificationText: 'The customer sees you on the map until you arrive.',
                enableWakeLock: true,
              )
            : null,
      );
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: trip ? ActivityType.automotiveNavigation : ActivityType.other,
        distanceFilter: trip ? 10 : 50,
        pauseLocationUpdatesAutomatically: !trip,
        showBackgroundLocationIndicator: trip,
        allowBackgroundLocationUpdates: trip,
      );
    } else {
      settings = LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: trip ? 10 : 50);
    }
    return Geolocator.getPositionStream(locationSettings: settings);
  }
}
