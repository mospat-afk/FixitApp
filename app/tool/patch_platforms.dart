// Adds what FixIt needs to the Android and iOS projects that `flutter create` generates.
// Safe to run more than once.   dart run tool/patch_platforms.dart
import 'dart:io';

void main() {
  _android();
  _ios();
  stdout.writeln('Platform files patched.');
}

void _android() {
  final f = File('android/app/src/main/AndroidManifest.xml');
  if (!f.existsSync()) {
    stderr.writeln('No Android project yet: run `flutter create --platforms android,ios .` first.');
    exit(1);
  }
  var s = f.readAsStringSync();
  const perms = [
    'android.permission.INTERNET',
    'android.permission.ACCESS_FINE_LOCATION',
    'android.permission.ACCESS_COARSE_LOCATION',
    // The provider's trip runs as a foreground service with a visible notification,
    // so no background-location permission is requested.
    'android.permission.FOREGROUND_SERVICE',
    'android.permission.FOREGROUND_SERVICE_LOCATION',
    'android.permission.WAKE_LOCK',
    'android.permission.POST_NOTIFICATIONS',
  ];
  final missing = perms.where((p) => !s.contains('"$p"')).map((p) => '    <uses-permission android:name="$p" />\n').join();
  if (missing.isNotEmpty) s = s.replaceFirst('<application', '${missing.trimLeft()}    <application');
  if (!s.contains('android.intent.action.DIAL')) {
    s = s.replaceFirst('</manifest>', '''    <queries>
        <intent><action android:name="android.intent.action.DIAL" /><data android:scheme="tel" /></intent>
        <intent><action android:name="android.intent.action.VIEW" /><data android:scheme="https" /></intent>
    </queries>
</manifest>''');
  }
  s = s.replaceFirst(RegExp(r'android:label="[^"]*"'), 'android:label="FixIt Connect"');
  // Lets the app reach a development backend over plain http. Remove for production builds (use https).
  if (!s.contains('usesCleartextTraffic')) s = s.replaceFirst('<application', '<application\n        android:usesCleartextTraffic="true"');
  f.writeAsStringSync(s);
}

void _ios() {
  final f = File('ios/Runner/Info.plist');
  if (!f.existsSync()) return;
  var s = f.readAsStringSync();
  final add = StringBuffer();
  void key(String k, String xml) {
    if (!s.contains('<key>$k</key>')) add.write('\t<key>$k</key>\n\t$xml\n');
  }

  key('NSLocationWhenInUseUsageDescription',
      '<string>FixIt uses your location while the app is open to show providers near you and, during a job, to share live position between you and the other person.</string>');
  key('NSCameraUsageDescription', '<string>Take a photo of the problem so the provider knows what to bring.</string>');
  key('NSPhotoLibraryUsageDescription', '<string>Choose a photo of the problem so the provider knows what to bring.</string>');
  key('UIBackgroundModes', '<array>\n\t\t<string>location</string>\n\t</array>');
  key('LSApplicationQueriesSchemes', '<array>\n\t\t<string>tel</string>\n\t\t<string>https</string>\n\t</array>');
  // Development only: allows http to a backend on your local network.
  key('NSAppTransportSecurity', '<dict>\n\t\t<key>NSAllowsLocalNetworking</key>\n\t\t<true/>\n\t</dict>');
  if (add.isNotEmpty) {
    final i = s.lastIndexOf('</dict>');
    s = s.substring(0, i) + add.toString() + s.substring(i);
  }
  s = s.replaceFirstMapped(RegExp(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)'), (m) => '${m[1]}FixIt Connect${m[2]}');
  f.writeAsStringSync(s);
}
