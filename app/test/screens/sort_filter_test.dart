import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_dashboard/students_tab.dart';
import 'package:bubblelibre/screens/results_screen.dart';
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

Future<void> _sortBy(WidgetTester tester, String option) async {
  await _tap(tester, find.byType(SortHeader));
  expect(find.text('Sort students'), findsOneWidget);
  await _tap(tester, find.text(option).last); // Results has a Score column too
  expect(find.text('Sort students'), findsNothing);
}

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

    testWidgets('each sort orders the rows, the header names it, and numbers never change', (tester) async {
      final db = testDb(tester);
      await _results(tester, db);
      const numbers = {'Reyes, Ana': '4', 'Cruz, Ben': '1', 'Lim, Dan': '3', 'Garcia, Mia': '2'};
      expect(find.text('Student, by last name'), findsOneWidget);
      expect(tester.getSize(find.byType(SortHeader)).height, greaterThanOrEqualTo(48));
      for (final (option, header, order) in [
        ('First name', 'Student, by first name', ['Reyes, Ana', 'Cruz, Ben', 'Lim, Dan', 'Garcia, Mia']),
        ('Student ID', 'Student, by ID', ['Garcia, Mia', 'Cruz, Ben', 'Lim, Dan', 'Reyes, Ana']),
        ('Score', 'Student, by score', ['Lim, Dan', 'Reyes, Ana', 'Cruz, Ben', 'Garcia, Mia']),
        ('Last name', 'Student, by last name', ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']),
      ]) {
        await _sortBy(tester, option);
        expect(find.text(header), findsOneWidget);
        expect(rowNames(tester, _names), order, reason: option);
        expect(_numbers(tester), numbers, reason: option);
      }
    });

    testWidgets('the sort sheet shows the class\'s first four; hiding scores drops Score and goes back to last name', (tester) async {
      final db = testDb(tester);
      await _results(tester, db);
      await _tap(tester, find.byType(SortHeader));
      for (final t in ['Cruz, Garcia, Lim, Reyes', 'Ana, Ben, Dan, Mia', 'Lowest first', 'Lowest first, on this quiz']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      await _tap(tester, find.text('Lowest first, on this quiz'));
      await _tap(tester, find.text('Hide scores'));
      expect(find.text('Student, by last name'), findsOneWidget);
      expect(rowNames(tester, _names), ['Cruz, Ben', 'Garcia, Mia', 'Lim, Dan', 'Reyes, Ana']);
      await _tap(tester, find.byType(SortHeader));
      expect(find.text('Lowest first, on this quiz'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
      await _tap(tester, find.text('Show scores'));
      expect(find.text('Student, by last name'), findsOneWidget); // it does not come back
    });

    testWidgets('large text on a narrow phone: the sort header wraps under No., with no overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      await _results(tester, db, width: 312, height: 2400);
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.byType(SortHeader)).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.text('No.')).dy));
      final missing = tester.renderObject<RenderParagraph>(find.descendant(of: find.byType(StudentFilterTrack), matching: find.textContaining('Missing', findRichText: true)).last);
      expect(missing.getMaxIntrinsicWidth(double.infinity), isPositive);
      expect(missing.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 7)), hasLength(1)); // not cut in two
    });

    for (final brightness in Brightness.values) {
      testWidgets('golden: the sort sheet, ${brightness.name}', (tester) async {
        final db = testDb(tester);
        await _results(tester, db, height: 844, width: 390, brightness: brightness);
        await _tap(tester, find.byType(SortHeader));
        await expectGuidelines(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sort_sheet${brightness == Brightness.dark ? '_dark' : ''}.png'));
      });
    }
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

    testWidgets('sorts by first name and ID without renumbering; there is no Score', (tester) async {
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db));
      await _tap(tester, find.text('Show scores'));
      await _tap(tester, find.byType(SortHeader));
      expect(find.text('Score'), findsNothing);
      await _tap(tester, find.text('First name'));
      expect(find.text('Student, by first name'), findsOneWidget);
      expect(order(tester), ['Reyes, Ana', 'Cruz, Ben', 'Lim, Cy', 'Tan, Dan']);
      expect(find.descendant(of: find.byType(StudentTableRow).first, matching: find.text('3')), findsOneWidget); // Reyes keeps 3
      await _sortBy(tester, 'Student ID');
      expect(order(tester), ['Reyes, Ana', 'Cruz, Ben', 'Lim, Cy', 'Tan, Dan']);
      expect(find.text('Student, by ID'), findsOneWidget);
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

    testWidgets('large text: the sort header wraps under No., with no overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = testDb(tester);
      await pumpDashboard(tester, db, await seedDashboard(tester, db), width: 360, height: 2400);
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.byType(SortHeader)).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.text('No.')).dy));
    });
  });
}
