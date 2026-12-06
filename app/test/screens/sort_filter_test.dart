import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/results_screen.dart';
import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/widgets/student_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'class_dashboard_test.dart' show pumpDashboard, seedDashboard;
import 'harness.dart';
import 'results_screen_test.dart' show rowNames, seed;

/// Last name: Cruz, Garcia, Lim, Reyes. First name: Ana, Ben, Dan, Mia. ID: Mia, Ben, Dan, Ana. Score: Dan 9, Ben (to check), Ana 18.
const _class = [
  ('004240', 'Ana Reyes', 18, false),
  ('004220', 'Ben Cruz', 16, true),
  ('004230', 'Dan Lim', 9, false),
  ('004210', 'Mia Garcia', null, false),
];
const _names = ['Reyes, Ana', 'Cruz, Ben', 'Lim, Dan', 'Garcia, Mia'];

Finder _seg(String text) => find.descendant(of: find.byType(StudentFilterTrack), matching: find.textContaining(text));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await settle(tester);
}

Finder _heading(String name) => find.byWidgetPredicate((w) => w is SortHeading && w.name == name);

/// Which arrow a heading shows: up, down, or the faint up-down; null for none.
String? _arrow(WidgetTester tester, String name) {
  final icons = find.descendant(of: _heading(name), matching: find.byType(BoardIcon));
  if (icons.evaluate().isEmpty) return null;
  final paths = tester.widget<BoardIcon>(icons).paths;
  return {BoardIcons.arrowUp.paths.first: 'up', BoardIcons.arrowDown.paths.first: 'down', BoardIcons.arrowUpDown.paths.first: 'updown'}[paths.first];
}

String? _hint(WidgetTester tester, String name) => tester.getSemantics(_heading(name)).hintOverrides?.onTapHint;

Future<(int, int)> _results(WidgetTester tester, AppDb db, {bool scores = true, double height = 1400, double width = 360, Brightness brightness = Brightness.light}) async {
  if (scores) await tester.runAsync(() => db.setPref('show_scores_in_lists', 'true'));
  final (quiz, list) = await seed(tester, db, _class);
  await pumpScreen(tester, db, ResultsScreen(quizId: quiz, classListId: list), height: height, width: width, brightness: brightness);
  return (quiz, list);
}

/// The number beside each name, top to bottom.
Map<String, String> _numbers(WidgetTester tester) => {
      for (final n in _names)
        if (find.text(n).evaluate().isNotEmpty)
          n: tester.widget<Text>(find.descendant(of: find.ancestor(of: find.text(n), matching: find.byType(InkWell)).first, matching: find.byKey(const ValueKey('no')))).data!,
    };

bool _fade(WidgetTester tester) => find.byKey(const ValueKey('edge-fade')).evaluate().isNotEmpty;

void main() {
  setUpAll(loadBundledFont);

  group('Results', () {
    testWidgets('All lists every student; each filter is on alone and counted', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      await _results(tester, db);
      expect(rowNames(tester, _names), ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']);
      for (final label in ['Show all students, 4', 'Show only sheets to check, 1', 'Show only students with no sheet, 1']) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      expect(find.textContaining('of 4 students'), findsNothing); // nothing is filtered
      await _tap(tester, _seg('To check'));
      expect(rowNames(tester, _names), ['Cruz, Ben']);
      expect(find.text('1 of 4 students'), findsOneWidget);
      await _tap(tester, _seg('Missing'));
      expect(rowNames(tester, _names), ['Garcia, Mia']);
      await tester.enterText(find.byType(TextField), 'mia');
      await settle(tester);
      expect(find.text('1 of 4 students match'), findsOneWidget);
      await _tap(tester, find.text('Show all'));
      expect(rowNames(tester, _names), ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
      expect(find.text('Show all'), findsNothing);
      handle.dispose();
    });

    testWidgets('tapping Student sorts A to Z then Z to A; No. does the same; numbers never change', (tester) async {
      final db = testDb(tester);
      await _results(tester, db);
      const numbers = {'Reyes, Ana': '4', 'Cruz, Ben': '1', 'Lim, Dan': '3', 'Garcia, Mia': '2'};
      expect(find.text('Sort students'), findsNothing);
      expect(find.textContaining('Student, by'), findsNothing);
      await _tap(tester, find.text('Student'));
      expect(rowNames(tester, _names), ['Reyes, Ana', 'Lim, Dan', 'Garcia, Mia', 'Cruz, Ben']);
      expect(_numbers(tester), numbers);
      await _tap(tester, find.text('No.'));
      expect(rowNames(tester, _names), ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']);
      expect(_numbers(tester), numbers);
    });

    testWidgets('Score: lowest first, then highest first; rows with no score stay last', (tester) async {
      final db = testDb(tester);
      await _results(tester, db);
      await _tap(tester, find.text('Score'));
      expect(rowNames(tester, _names), ['Lim, Dan', 'Reyes, Ana', 'Cruz, Ben', 'Garcia, Mia']);
      await _tap(tester, find.text('Score'));
      expect(rowNames(tester, _names), ['Reyes, Ana', 'Lim, Dan', 'Cruz, Ben', 'Garcia, Mia']);
      await _tap(tester, find.text('Student')); // a new heading starts A to Z
      expect(rowNames(tester, _names), ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']);
    });

    testWidgets('every sortable heading shows an arrow, faint unless sorted by it; a tap on the arrow sorts', (tester) async {
      final db = testDb(tester);
      await _results(tester, db);
      expect(_arrow(tester, 'Student'), 'up');
      expect(_arrow(tester, 'Score'), 'updown');
      await tester.tap(find.descendant(of: _heading('Score'), matching: find.byType(BoardIcon)));
      await settle(tester);
      expect(_arrow(tester, 'Score'), 'up');
      expect(_arrow(tester, 'Student'), 'updown');
      expect(rowNames(tester, _names), ['Lim, Dan', 'Reyes, Ana', 'Cruz, Ben', 'Garcia, Mia']);
      await _tap(tester, find.text('Score'));
      expect(_arrow(tester, 'Score'), 'down');
    });

    testWidgets('hiding scores while sorted by Score goes back to Student A to Z; Score is plain text', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      await _results(tester, db);
      await _tap(tester, find.text('Score'));
      await _tap(tester, find.text('Hide scores'));
      expect(rowNames(tester, _names), ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']);
      expect(_arrow(tester, 'Student'), 'up');
      expect(_arrow(tester, 'Score'), isNull);
      await tester.tap(find.text('Score'), warnIfMissed: false);
      await settle(tester);
      expect(rowNames(tester, _names), ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']);
      expect(tester.getSemantics(_heading('Score')).getSemanticsData().flagsCollection.isButton, isFalse);
      handle.dispose();
    });

    testWidgets('what TalkBack says', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      await _results(tester, db);
      expect(find.bySemanticsLabel('Student, sorted A to Z'), findsOneWidget);
      expect(_hint(tester, 'Student'), 'sort Z to A');
      expect(find.bySemanticsLabel('Score'), findsOneWidget);
      expect(_hint(tester, 'Score'), 'sort lowest first');
      await _tap(tester, find.text('Score'));
      expect(find.bySemanticsLabel('Score, sorted lowest first'), findsOneWidget);
      expect(_hint(tester, 'Score'), 'sort highest first');
      expect(_hint(tester, 'Student'), 'sort A to Z');
      await _tap(tester, find.text('Score'));
      expect(find.bySemanticsLabel('Score, sorted highest first'), findsOneWidget);
      expect(_hint(tester, 'Score'), 'sort lowest first');
      handle.dispose();
    });

    testWidgets('every heading is at least 48 x 48, at 2x text too', (tester) async {
      final db = testDb(tester);
      await _results(tester, db);
      for (final name in ['Student', 'Score']) {
        final size = tester.getSize(find.descendant(of: _heading(name), matching: find.byType(InkWell)));
        expect(size.height, greaterThanOrEqualTo(48), reason: name);
        expect(size.width, greaterThanOrEqualTo(48), reason: name);
      }
    });

    testWidgets('large text on a narrow phone: Student is under No., one button, with no overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      await _results(tester, db, width: 312, height: 2400);
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('Student')).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.text('No.')).dy));
      for (final name in ['Student', 'Score']) {
        final size = tester.getSize(find.descendant(of: _heading(name), matching: find.byType(InkWell)));
        expect(size.height, greaterThanOrEqualTo(48), reason: name);
        expect(size.width, greaterThanOrEqualTo(48), reason: name);
      }
      final missing = tester.renderObject<RenderParagraph>(find.descendant(of: find.byType(StudentFilterTrack), matching: find.textContaining('Missing', findRichText: true)).last);
      expect(missing.getMaxIntrinsicWidth(double.infinity), isPositive);
      expect(missing.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 7)), hasLength(1)); // not cut in two
    });
  });

  group('Students tab', () {
    List<String> order(WidgetTester tester) => rowNames(tester, ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan']);

    testWidgets('one filter at a time, with counts, and Show all clears the filter and the search', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db));
      expect(find.bySemanticsLabel('Show all students, 4'), findsOneWidget);
      await _tap(tester, _seg('Missing'));
      expect(order(tester), ['Cruz, Ben', 'Lim, Cy', 'Tan, Dan']);
      expect(find.text('3 of 4 students'), findsOneWidget);
      await _tap(tester, _seg('To check'));
      expect(order(tester), ['Reyes, Ana']); // not both at once
      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester);
      expect(find.text('0 of 4 students match'), findsOneWidget);
      await _tap(tester, find.text('Show all'));
      expect(order(tester), hasLength(4));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
      handle.dispose();
    });

    testWidgets('sorts by tapping a heading; numbers never change; quiz headings sort by score', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db));
      await _tap(tester, find.text('Show scores'));
      expect(order(tester), ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan']);
      await _tap(tester, find.text('Student'));
      expect(order(tester), ['Tan, Dan', 'Reyes, Ana', 'Lim, Cy', 'Cruz, Ben']);
      expect(find.descendant(of: find.byType(StudentTableRow).first, matching: find.text('4')), findsOneWidget); // Tan keeps 4
      await _tap(tester, find.text('No.'));
      expect(order(tester), ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan']);
      await _tap(tester, find.text('Quiz 2'));
      expect(order(tester), ['Lim, Cy', 'Cruz, Ben', 'Reyes, Ana', 'Tan, Dan']); // Ana's is to check, Dan has none: last
      await _tap(tester, find.text('Quiz 2'));
      expect(order(tester), ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan']);
      expect(find.text('Sort students'), findsNothing);
    });

    testWidgets('the arrows: faint on every sortable heading, solid on the sorted one; none with scores hidden', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db));
      expect(_arrow(tester, 'Student'), 'up'); // Student sorts with scores hidden; the quizzes do not
      expect(_arrow(tester, 'Quiz 2'), isNull);
      await _tap(tester, find.text('Show scores'));
      expect(_arrow(tester, 'Student'), 'up');
      for (final q in ['Quiz 1', 'Quiz 2', 'Quiz 3', 'Quiz 4']) {
        expect(_arrow(tester, q), 'updown', reason: q);
      }
      await tester.tap(find.descendant(of: _heading('Quiz 2'), matching: find.byType(BoardIcon)));
      await settle(tester);
      expect(_arrow(tester, 'Quiz 2'), 'up');
      expect(_arrow(tester, 'Student'), 'updown');
      await _tap(tester, find.text('Quiz 2'));
      expect(_arrow(tester, 'Quiz 2'), 'down');
    });

    testWidgets('with scores hidden the quiz headings do nothing; hiding while sorted by a quiz goes back to Student', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db));
      await tester.tap(find.text('Quiz 2'), warnIfMissed: false);
      await settle(tester);
      expect(order(tester), ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan']);
      expect(tester.getSemantics(_heading('Quiz 2')).getSemanticsData().flagsCollection.isButton, isFalse);
      await _tap(tester, find.text('Show scores'));
      await _tap(tester, find.text('Quiz 2'));
      expect(order(tester), ['Lim, Cy', 'Cruz, Ben', 'Reyes, Ana', 'Tan, Dan']);
      await _tap(tester, find.text('Hide scores'));
      expect(order(tester), ['Cruz, Ben', 'Lim, Cy', 'Reyes, Ana', 'Tan, Dan']);
      expect(_arrow(tester, 'Student'), 'up');
      handle.dispose();
    });

    testWidgets('what TalkBack says; every heading is at least 48 x 48', (tester) async {
      final handle = tester.ensureSemantics();
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db));
      await _tap(tester, find.text('Show scores'));
      expect(find.bySemanticsLabel('Student, sorted A to Z'), findsOneWidget);
      expect(_hint(tester, 'Student'), 'sort Z to A');
      expect(find.bySemanticsLabel('Quiz 2'), findsOneWidget);
      expect(_hint(tester, 'Quiz 2'), 'sort by score, lowest first');
      // the long-press tooltip is not read on top of the label: TalkBack would say the name twice
      expect(tester.getSemantics(_heading('Quiz 2')).getSemanticsData().tooltip, isEmpty);
      await _tap(tester, find.text('Quiz 2'));
      expect(find.bySemanticsLabel('Quiz 2, sorted lowest score first'), findsOneWidget);
      expect(_hint(tester, 'Quiz 2'), 'sort highest first');
      expect(_hint(tester, 'Student'), 'sort A to Z');
      await _tap(tester, find.text('Quiz 2'));
      expect(find.bySemanticsLabel('Quiz 2, sorted highest score first'), findsOneWidget);
      expect(_hint(tester, 'Quiz 2'), 'sort lowest first');
      for (final name in ['Student', 'Quiz 1', 'Quiz 2']) {
        final size = tester.getSize(find.descendant(of: _heading(name), matching: find.byType(InkWell)));
        expect(size.height, greaterThanOrEqualTo(48), reason: name);
        expect(size.width, greaterThanOrEqualTo(48), reason: name);
      }
      handle.dispose();
    });

    testWidgets('the right edge fades while quiz columns are off screen, and clears at the end', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db));
      expect(find.byKey(const ValueKey('edge-fade')), findsNWidgets(2)); // the header and the rows
      await tester.dragFrom(tester.getCenter(find.byType(StudentTableRow).first) + const Offset(180, 0), const Offset(-600, 0));
      await settle(tester);
      expect(_fade(tester), isFalse);
      await tester.dragFrom(tester.getCenter(find.byType(StudentTableRow).first) + const Offset(180, 0), const Offset(600, 0));
      await settle(tester);
      expect(_fade(tester), isTrue);
    });

    testWidgets('no fade when every column fits', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db), width: 600);
      expect(_fade(tester), isFalse);
    });

    testWidgets('large text: Student is under No., one 48-high button, with no overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db), width: 360, height: 2400);
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('Student')).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.text('No.')).dy));
      for (final name in ['Student']) {
        final size = tester.getSize(find.descendant(of: _heading(name), matching: find.byType(InkWell)));
        expect(size.height, greaterThanOrEqualTo(48), reason: name);
        expect(size.width, greaterThanOrEqualTo(48), reason: name);
      }
    });
  });
}
