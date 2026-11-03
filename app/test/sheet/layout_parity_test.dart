import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/sheet/layout.dart';
import 'package:bubblelibre/sheet/template.dart';
import 'package:bubblelibre/sheet/text_widths.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

void main() {
  for (final MapEntry(key: name, value: fx) in sheetFixtures().entries) {
    if (!fx.containsKey('spec')) continue;
    test('$name lays out like the engine', () {
      expectClose(layoutSheet(fx['spec'] as Map<String, dynamic>), fx['template']);
    });
  }

  final bad = jsonDecode(File('test/fixtures/bad_specs.json').readAsStringSync()) as List;
  for (final (i, spec) in bad.cast<Map<String, dynamic>>().indexed) {
    test('bad spec $i raises LayoutError like the engine', () {
      expect(() => layoutSheet(spec), throwsA(isA<LayoutError>()));
    });
  }

  final random = jsonDecode(File('test/fixtures/random_layouts.json').readAsStringSync()) as List;
  for (final (i, fx) in random.cast<Map<String, dynamic>>().indexed) {
    test('random spec $i lays out like the engine', () {
      final spec = fx['spec'] as Map<String, dynamic>;
      if (fx['error'] == true) {
        expect(() => layoutSheet(spec), throwsA(isA<LayoutError>()));
      } else {
        expectClose(layoutSheet(spec), fx['template']);
        Template.fromJson(fx['template'] as Map<String, dynamic>); // the engine template loads too
      }
    });
  }

  test('LayoutError is a TemplateError', () {
    expect(LayoutError('x'), isA<TemplateError>());
  });

  test('text width table is the engine one', () {
    final engine = jsonDecode(File('../engine/bubblelibre/text_widths.json').readAsStringSync());
    expect(textWidths, engine);
  });
}
