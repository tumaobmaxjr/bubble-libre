import 'dart:convert';

import 'package:bubblelibre/sheet/template.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

void main() {
  for (final MapEntry(key: name, value: fx) in sheetFixtures().entries) {
    test('$name expands like the engine', () {
      final t = Template.fromJson(fx['template'] as Map<String, dynamic>);
      final expanded = [
        for (final q in t.questions)
          {'id': q.id, 'centers': [for (final row in q.centers) [for (final c in row) [c.dx, c.dy]]]}
      ];
      expectClose(expanded, fx['expanded']);
      final markers = fx['markers'] as Map<String, dynamic>;
      expectClose({
        for (final e in t.markerSquaresMm().entries) '${e.key}': [for (final p in e.value) [p.dx, p.dy]]
      }, markers['squares']);
      expect({for (final e in t.markerIds().entries) '${e.key}': e.value}, markers['ids']);
    });
  }

  test('format 2 templates expand like the engine', () {
    var n = 0;
    for (final MapEntry(key: name, value: fx) in sheetFixtures().entries) {
      final doc = fx['template'] as Map<String, dynamic>;
      final t = Template.fromJson(doc);
      if (doc['format'] == 1) {
        expect((t.perPage, t.letters), (1, false), reason: name);
        continue;
      }
      n++;
      expect(t.perPage, (doc['print'] as Map)['per_page'], reason: name);
      expect(t.letters, (doc['bubble'] as Map)['letters'] ?? false, reason: name);
      expect((t.widthMm, t.heightMm), (210.0, 148.5), reason: name);
    }
    expect(n, greaterThanOrEqualTo(3));
    expect(templateFormats, {1, 2});
  });

  test('format 3 is refused', () {
    final doc = sheetFixtures()['sheet_half-20abcd.json']!['template'] as Map<String, dynamic>;
    for (final fmt in [0, 3, '2', null]) {
      expect(() => Template.fromJson({...doc, 'format': fmt}), throwsA(isA<TemplateError>()), reason: '$fmt');
    }
    expect(() => Template.fromJson({...doc, 'format': 3}),
        throwsA(isA<TemplateError>().having((e) => e.message, 'message', 'unsupported template format 3, expected one of (1, 2)')));
  });

  test('bad format 2 templates are refused', () {
    Map<String, dynamic> doc() =>
        jsonDecode(jsonEncode(sheetFixtures()['sheet_half-20abcd.json']!['template'])) as Map<String, dynamic>;
    final damages = <void Function(Map<String, dynamic>)>[
      (d) => d.remove('print'),
      (d) => (d['print'] as Map).remove('per_page'),
      (d) => (d['print'] as Map)['per_page'] = 1,
      (d) => (d['print'] as Map)['per_page'] = 3,
      (d) => (d['print'] as Map)['per_page'] = 2.0,
      (d) => (d['print'] as Map)['paper'] = 'letter',
      (d) => d['print'] = 'a4',
      (d) => (d['bubble'] as Map)['letters'] = 'yes',
    ];
    for (final (i, damage) in damages.indexed) {
      final d = doc();
      damage(d);
      expect(() => Template.fromJson(d), throwsA(isA<TemplateError>()), reason: 'damage $i');
    }
    final d = doc();
    (d['bubble'] as Map).remove('letters');
    expect(Template.fromJson(d).letters, isFalse);
  });

  test('bad templates raise TemplateError', () {
    Map<String, dynamic> base() => {
          'format': 1,
          'id': 5,
          'blocks': [
            {'type': 'options', 'options': 4, 'first': 1, 'count': 3, 'x_mm': 40, 'y_mm': 100}
          ],
        };
    expect(Template.fromJson(base()).questions, hasLength(3));
    expect(() => Template.fromJson({...base(), 'format': 2}), throwsA(isA<TemplateError>()));
    expect(() => Template.fromJson({...base(), 'id': 62500}), throwsA(isA<TemplateError>()));
    expect(() => Template.fromJson({...base(), 'blocks': [{'type': 'essay', 'x_mm': 1, 'y_mm': 1}]}),
        throwsA(isA<TemplateError>()));
    expect(() => Template.fromJson({...base(), 'blocks': [{'type': 'options', 'x_mm': 40, 'y_mm': 100}]}),
        throwsA(isA<TemplateError>()));
    final twice = [...base()['blocks'] as List, ...base()['blocks'] as List];
    expect(() => Template.fromJson({...base(), 'blocks': twice}), throwsA(isA<TemplateError>()));
    expect(() => Template.fromJson({...base(), 'blocks': [
          {'type': 'options', 'options': 4, 'first': 1, 'count': 1, 'x_mm': 10, 'y_mm': 10}
        ]}), throwsA(isA<TemplateError>()));
  });
}
