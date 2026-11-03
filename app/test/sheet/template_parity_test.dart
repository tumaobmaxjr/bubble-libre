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
