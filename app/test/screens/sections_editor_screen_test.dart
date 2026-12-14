import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/sections_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _base = {'paper': 'a4', 'student_id_digits': 6};

/// A page that opens the sections screen and keeps what it returns.
Future<List<Map<String, dynamic>>?> Function() _open(WidgetTester tester, AppDb db, List<Map<String, dynamic>> sections) {
  List<Map<String, dynamic>>? out;
  return () async {
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () async {
        out = await Navigator.push<List<Map<String, dynamic>>>(context, MaterialPageRoute(
          builder: (_) => SectionsEditorScreen(heading: 'New quiz · Math Quiz 4', base: _base, sections: sections, passPercent: 70),
        ));
      },
      child: const Text('Back on the form'),
    )), height: 1200);
    await tester.tap(find.text('Back on the form'));
    await settle(tester);
    return out;
  };
}

Finder _count(int section) => find.byKey(ValueKey('section-count-$section'));

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await settle(tester);
}

void main() {
  setUpAll(loadBundledFont);

  testWidgets('10 True / False + 20 A to D makes one 30-question template, to pass 21 at 70%', (tester) async {
    final db = testDb(tester);
    final sections = <Map<String, dynamic>>[{...abcd, 'count': 20}];
    await _open(tester, db, sections)();
    expect(find.text('NEW QUIZ · MATH QUIZ 4'), findsOneWidget);
    expect(find.text('Sections'), findsOneWidget);
    expect(find.text('Questions 1 to 20'), findsOneWidget);

    await tester.tap(find.text('True / False'));
    await settle(tester);
    await tester.enterText(_count(0), '10');
    await settle(tester);
    await _tap(tester, 'Add a section');
    await tester.enterText(_count(1), '20');
    await settle(tester);
    expect(find.text('Questions 1 to 10'), findsOneWidget);
    expect(find.text('Questions 11 to 30'), findsOneWidget);
    expect(find.text('30'), findsOneWidget); // total
    expect(find.text('70%'), findsOneWidget);
    expect(find.textContaining('21'), findsOneWidget);
    expect(find.text('10 True / False + 20 A to D · one answer sheet, two parts'), findsOneWidget);
  });

  testWidgets('Use these sections returns them, laid out as one template', (tester) async {
    final db = testDb(tester);
    List<Map<String, dynamic>>? out;
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () async => out = await Navigator.push<List<Map<String, dynamic>>>(context, MaterialPageRoute(
        builder: (_) => const SectionsEditorScreen(
            heading: 'x', base: _base, sections: [{'type': 'true_false', 'count': 10}, {'type': 'options', 'options': 4, 'count': 20}], passPercent: 70),
      )),
      child: const Text('Open'),
    )), height: 1200);
    await _tap(tester, 'Open');
    await _tap(tester, 'Use these sections');
    expect(out, hasLength(2));
    final id = await tester.runAsync(() => createQuiz(db, {..._base, 'name': 'Q', 'sections': out}));
    final t = templateOf((await tester.runAsync<Quiz?>(() => db.getQuiz(id!)))!);
    expect(questionCount(t), 30);
    expect(t.question('q1').answerType, 'true_false');
    expect(t.question('q11').colLabels, hasLength(4));
  });

  testWidgets('sections totalling more than 100 cannot be used', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, [{'type': 'true_false', 'count': 95}])();
    await _tap(tester, 'Add a section'); // 10 more
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Use these sections')).onPressed, isNull);
    expect(find.text('A quiz can have at most 100 questions.'), findsOneWidget);
    await tester.enterText(_count(1), '5');
    await settle(tester);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Use these sections')).onPressed, isNotNull);
  });

  testWidgets('one section past what fits names the limit', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, [{'type': 'options', 'options': 5, 'count': 79}])();
    expect(find.text('A to E fits up to 78 questions on A4.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Use these sections')).onPressed, isNull);
    await tester.enterText(_count(0), '78');
    await settle(tester);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Use these sections')).onPressed, isNotNull);
  });

  testWidgets('mixed sections that do not fit on the page cannot be used', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, [{'type': 'options', 'options': 5, 'count': 90}, {...abcd, 'count': 10}])();
    expect(find.text('These questions do not fit on one page.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Use these sections')).onPressed, isNull);
  });

  testWidgets('an empty section cannot be used', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, [{...abcd, 'count': 20}, {...abcd, 'count': 5}])();
    await tester.enterText(_count(1), '');
    await settle(tester);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Use these sections')).onPressed, isNull);
    expect(find.text('Each section needs at least one question.'), findsOneWidget);
  });

  testWidgets('the steppers change a section by one, within 1 to 100', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, [{...abcd, 'count': 2}, {...abcd, 'count': 5}])();
    await tester.tap(find.byTooltip('Fewer questions in section 1'));
    await settle(tester);
    expect(find.text('Questions 1 to 1'), findsNothing);
    expect(find.text('Question 1'), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove).first).onPressed, isNull);
    await tester.tap(find.byTooltip('More questions in section 2'));
    await settle(tester);
    expect(find.text('Questions 2 to 7'), findsOneWidget);
  });

  testWidgets('a section can be removed, but not the last', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, [{...abcd, 'count': 20}, {...abcd, 'count': 5}])();
    await tester.tap(find.byTooltip('Remove section 2'));
    await settle(tester);
    expect(find.text('Section 2'), findsNothing);
    expect(find.byTooltip('Remove section 1'), findsNothing);
  });

  testWidgets('a type this screen does not offer is kept and read-only', (tester) async {
    final db = testDb(tester);
    const old = {'type': 'multi_select', 'options': 5, 'count': 5};
    List<Map<String, dynamic>>? out;
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () async => out = await Navigator.push<List<Map<String, dynamic>>>(context, MaterialPageRoute(
        builder: (_) => const SectionsEditorScreen(heading: 'x', base: _base, sections: [old, {'type': 'options', 'options': 4, 'count': 3}], passPercent: 70),
      )),
      child: const Text('Open'),
    )), height: 1200);
    await _tap(tester, 'Open');
    expect(find.text('Select all that apply'), findsWidgets);
    expect(find.byTooltip('Remove section 1'), findsNothing);
    expect(find.byTooltip('More questions in section 1'), findsNothing);
    expect(_count(0), findsNothing);
    expect(find.text('Questions 6 to 8'), findsOneWidget);
    await _tap(tester, 'Use these sections');
    expect(out!.first, old);
  });

  testWidgets('an A to C section from the form stays A to C', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, [{'type': 'options', 'options': 3, 'count': 20}])();
    expect(find.text('A to C'), findsOneWidget);
    expect(_count(0), findsOneWidget);
  });

  testWidgets('Cancel returns nothing', (tester) async {
    final db = testDb(tester);
    List<Map<String, dynamic>>? out = const [];
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () async => out = await Navigator.push<List<Map<String, dynamic>>>(context, MaterialPageRoute(
        builder: (_) => const SectionsEditorScreen(heading: 'x', base: _base, sections: [{'type': 'options', 'options': 4, 'count': 3}], passPercent: 70),
      )),
      child: const Text('Open'),
    )), height: 1200);
    await _tap(tester, 'Open');
    await _tap(tester, 'Add a section');
    await _tap(tester, 'Cancel');
    expect(out, isNull);
  });

  for (final (brightness, golden) in [(Brightness.light, 'sections_screen'), (Brightness.dark, 'sections_screen_dark')]) {
    testWidgets('Sections meets the guidelines and looks right: $golden', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const SectionsEditorScreen(
          heading: 'New quiz · Math Quiz 4',
          base: _base,
          sections: [{'type': 'true_false', 'count': 10}, {'type': 'options', 'options': 4, 'count': 20}],
          passPercent: 70), height: 1100, brightness: brightness);
      await expectGuidelines(tester);
      await expectLater(find.byType(SectionsEditorScreen), matchesGoldenFile('goldens/$golden.png'));
    });
  }

  testWidgets('each section has its own Points each', (tester) async {
    final db = testDb(tester);
    final sections = <Map<String, dynamic>>[{...abcd, 'count': 5}, {'type': 'true_false', 'count': 5}];
    final done = _open(tester, db, sections);
    await done();
    await tester.tap(find.byTooltip('More points in section 2'));
    await settle(tester);
    expect(find.text('1.5'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Fewer points in section 2'));
      await settle(tester);
    }
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove).last).onPressed, isNull, reason: '0.5 is the least');
  });

  testWidgets('a select-all section picks How to score; others have none', (tester) async {
    final db = testDb(tester);
    List<Map<String, dynamic>>? out;
    await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
      onPressed: () async => out = await Navigator.push<List<Map<String, dynamic>>>(context, MaterialPageRoute(
        builder: (_) => const SectionsEditorScreen(
            heading: 'x', base: _base, sections: [{'type': 'multi_select', 'options': 4, 'count': 5}, {'type': 'options', 'options': 4, 'count': 5}], passPercent: 70),
      )),
      child: const Text('Open'),
    )), height: 1600);
    await _tap(tester, 'Open');
    expect(find.text('How to score'), findsOneWidget);
    await _tap(tester, 'All or nothing');
    await _tap(tester, 'Count each right answer');
    expect(find.text('Shading every letter gets full points.'), findsOneWidget);
    await _tap(tester, 'Use these sections');
    expect(out![0]['scoring'], 'partial_right');
    expect(out![1].containsKey('scoring'), isFalse);
  });
}
