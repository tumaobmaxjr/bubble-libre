import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // ADR-0006: the release app must not be able to reach the network.
  test('main AndroidManifest.xml removes INTERNET, even if a plugin asks for it', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    const remove = '<uses-permission android:name="android.permission.INTERNET" tools:node="remove" />';
    expect(manifest, contains(remove));
    expect(manifest.replaceAll(remove, ''), isNot(contains('android.permission.INTERNET')));
  });

  // Auto Backup runs outside the app, so it would copy the database, photos included, to the cloud.
  test('main AndroidManifest.xml turns Android Auto Backup off', () {
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(), contains('android:allowBackup="false"'));
  });

  // The debug build installs beside the release one; its own name keeps a teacher's real data out of it.
  test('the release app is BubbleLibre, a beta BubbleLibre Beta with its own icon, and the debug app BubbleLibre debug', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:label="@string/app_name"'));
    expect(manifest, contains(r'android:icon="${appIcon}"'));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('val beta = flutter.versionName.contains("-beta")'));
    expect(gradle, contains('resValue("string", "app_name", if (beta) "BubbleLibre Beta" else "BubbleLibre")'));
    expect(gradle, contains('manifestPlaceholders["appIcon"] = if (beta) "@mipmap/ic_launcher_beta" else "@mipmap/ic_launcher"'));
    expect(File('android/app/src/main/res/values/strings.xml').readAsStringSync(), isNot(contains('name="app_name"')));
    expect(RegExp(r'<string name="app_name">(.*)</string>').firstMatch(File('android/app/src/debug/res/values/strings.xml').readAsStringSync())![1], 'BubbleLibre debug');
  });
}
