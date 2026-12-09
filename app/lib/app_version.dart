import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// pubspec.yaml's version as the screen shows it, until Android answers. A test holds the two together.
const pubspecVersion = '1.0.0-beta.1 (1)';

/// The installed version, `versionName (versionCode)`, from Android's PackageManager.
final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    return await const MethodChannel('bubblelibre/app').invokeMethod<String>('version') ?? pubspecVersion;
  } on PlatformException {
    return pubspecVersion;
  } on MissingPluginException {
    return pubspecVersion; // no channel here: tests, iOS
  }
});

/// `1.2.0 (14)` as the website takes it: `1.2.0+14`.
String versionQuery(String shown) => shown.replaceFirst(' (', '+').replaceFirst(')', '');

/// A test build: its versionName has `-beta`, as release.sh builds it from pubspec.
bool isBetaVersion(String shown) => shown.contains('-beta');
