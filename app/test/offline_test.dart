import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // ADR-0006: the release app must not be able to reach the network.
  test('main AndroidManifest.xml does not request INTERNET', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, isNot(contains('android.permission.INTERNET')));
  });
}
