import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:latlong2/latlong.dart';

/// Build-time settings. Override with --dart-define, for example:
///   flutter run --dart-define=API_BASE=http://192.168.1.20:3000
class AppConfig {
  /// The FixIt backend. 10.0.2.2 is your computer, as seen from the Android emulator.
  /// In the web build, an empty API_BASE means "the server this page came from", so one
  /// deployed backend serves both the API and the app.
  static const _apiBaseDefine = String.fromEnvironment('API_BASE');
  static String get apiBase {
    if (_apiBaseDefine.isNotEmpty) return _apiBaseDefine;
    return kIsWeb ? Uri.base.origin : 'http://10.0.2.2:3000';
  }

  /// Map tiles. OpenStreetMap's own servers are fine for development only:
  /// use a tile provider (MapTiler, Stadia, Mapbox, Thunderforest) with a key before launch.
  static const tileUrl = String.fromEnvironment('TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

  static const userAgentPackage = 'bw.fixit.connect';

  /// Gaborone CBD: where the map starts before we know the user's location.
  static const defaultCenter = LatLng(-24.6545, 25.9086);

  /// How often a customer's phone sends its position while the app is open.
  static const customerLocationEvery = Duration(seconds: 10);
}
