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
}
