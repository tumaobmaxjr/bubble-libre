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

  // Play lists every permission in the APK; the plugins' unused ones would show as storage and network access.
  test('main AndroidManifest.xml removes the storage and network-state permissions plugins add', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final p in ['WRITE_EXTERNAL_STORAGE', 'READ_EXTERNAL_STORAGE', 'ACCESS_NETWORK_STATE']) {
      expect(manifest, contains('<uses-permission android:name="android.permission.$p" tools:node="remove" />'));
    }
  });

  // The backup folder: a picked folder kept across restarts, and an existing file updated in place (truncated, never
  // plain "w"), with a .partial swap only for a provider that refuses both truncating modes.
  test('MainActivity updates the file in the picked folder in place', () {
    final kt = File('android/app/src/main/kotlin/org/bubblelibre/bubblelibre/MainActivity.kt').readAsStringSync();
    expect(kt, contains('"bubblelibre/folder"'));
    expect(kt, contains('takePersistableUriPermission'));
    expect(kt, contains('listOf("wt", "rwt")'));
    expect(kt, contains('.partial'));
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
