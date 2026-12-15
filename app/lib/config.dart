import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:latlong2/latlong.dart';

import 'web_globals.dart';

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
  /// Investor demo build only (--dart-define=DEMO=true): `?as=customer` or `?as=kabo` signs in a sample account.
  static const demo = bool.fromEnvironment('DEMO');
  static String? get demoAs => demo ? (Uri.base.queryParameters['as'] ?? pageSetting('fxAs')) : null;

  /// Web links ending in `?join=provider` (and the demo's `?as=new` phone) open the login screen in provider mode.
  static bool get openAsProvider => kIsWeb && (Uri.base.queryParameters['join'] == 'provider' || demoAs == 'new');

  static const tileUrl = String.fromEnvironment('TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

  /// Regulated trades: a licence number is required at sign-up and checked in person (same list as the server).
  static const licensedTrades = ['Electrician', 'Plumber', 'Pest control'];

  static const userAgentPackage = 'bw.fixit.connect';

  /// Gaborone CBD: where the map starts before we know the user's location.
  static const defaultCenter = LatLng(-24.6545, 25.9086);

  /// How often a customer's phone sends its position while the app is open.
  /// The brief: every 5 to 10 s while the app is open (providers: 10 to 15 s online, 3 to 5 s on a trip).
  static const customerLocationEvery = Duration(seconds: 8);
}
