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

  test('half-page specs lay out like the engine', () {
    final half = {
      for (final MapEntry(key: name, value: fx) in sheetFixtures().entries)
        if ((fx['template'] as Map)['format'] == 2) name: fx
    };
    expect(half, hasLength(greaterThanOrEqualTo(3)));
    for (final MapEntry(key: name, value: fx) in half.entries) {
      expectClose(layoutSheet(fx['spec'] as Map<String, dynamic>), fx['template'], path: name);
    }
  });

  test('printed text widths add up exactly as the engine adds them', () {
    final cases = jsonDecode(File('test/fixtures/text_mm.json').readAsStringSync()) as List;
    for (final c in cases.cast<Map<String, dynamic>>()) {
      expect(textMm(c['text'] as String, (c['size'] as num).toDouble()), c['mm'], reason: '${c['text']} at ${c['size']}');
    }
  });

  test('lettersInBubbles is the engine value', () {
    final fx = sheetFixtures()['sheet_half-20abcd.json']!;
    expect((fx['spec'] as Map).containsKey('letters'), isFalse);
    expect(lettersInBubbles, ((fx['template'] as Map)['bubble'] as Map)['letters']);
  });

  final errors = jsonDecode(File('test/fixtures/layout_errors.json').readAsStringSync()) as List;
  for (final (i, fx) in errors.cast<Map<String, dynamic>>().indexed) {
    test('layout error $i says what the engine says', () {
      expect(() => layoutSheet(fx['spec'] as Map<String, dynamic>),
          throwsA(isA<LayoutError>().having((e) => e.message, 'message', fx['error'])));
    });
  }

  final perPage = jsonDecode(File('test/fixtures/random_per_page_layouts.json').readAsStringSync()) as List;
  test('random per_page specs lay out like the engine', () {
    for (final (i, fx) in perPage.cast<Map<String, dynamic>>().indexed) {
      final spec = fx['spec'] as Map<String, dynamic>;
      if (fx.containsKey('error')) {
        expect(() => layoutSheet(spec), throwsA(isA<LayoutError>().having((e) => e.message, 'message', fx['error'])),
            reason: 'spec $i');
      } else {
        expectClose(layoutSheet(spec), fx['template'], path: 'spec $i');
        Template.fromJson(fx['template'] as Map<String, dynamic>);
      }
    }
  });

  test('LayoutError is a TemplateError', () {
    expect(LayoutError('x'), isA<TemplateError>());
  });

  test('text width table is the engine one', () {
    final engine = jsonDecode(File('../engine/bubblelibre/text_widths.json').readAsStringSync());
    expect(textWidths, engine);
  });
}
