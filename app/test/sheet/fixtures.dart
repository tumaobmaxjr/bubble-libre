import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The sheet fixtures written by engine/tools/export_app_fixtures.py.
Map<String, Map<String, dynamic>> sheetFixtures() => {
      for (final f in Directory('test/fixtures').listSync().whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
        if (f.path.split('/').last.startsWith('sheet_'))
          f.path.split('/').last: jsonDecode(f.readAsStringSync()) as Map<String, dynamic>,
    };

/// Deep equality where numbers match within [tol], whatever their int/double type.
void expectClose(Object? actual, Object? expected, {double tol = 1e-9, String path = r'$'}) {
  if (expected is num) {
    expect(actual, isA<num>(), reason: path);
    expect((actual as num) - expected, inInclusiveRange(-tol, tol), reason: '$path: $actual vs $expected');
  } else if (expected is Map) {
    expect(actual, isA<Map>(), reason: path);
    expect((actual as Map).keys.toSet(), expected.keys.toSet(), reason: path);
    for (final k in expected.keys) {
      expectClose(actual[k], expected[k], tol: tol, path: '$path.$k');
    }
  } else if (expected is List) {
    expect(actual, isA<List>(), reason: path);
    expect((actual as List).length, expected.length, reason: path);
    for (var i = 0; i < expected.length; i++) {
      expectClose(actual[i], expected[i], tol: tol, path: '$path[$i]');
    }
  } else {
    expect(actual, expected, reason: path);
  }
}
