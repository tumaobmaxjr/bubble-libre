import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_lists_screen.dart';
import 'package:bubblelibre/screens/quizzes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Board ListOrder: Classes and Home, sorted by Changed (newest first) and by Name.
void main() {
  setUpAll(loadBundledFont);

  Future<void> classes(WidgetTester tester, AppDb db) => tester.runAsync(() async {
        for (final (name, color, at) in [('Grade 8 Rizal', '#3B82C4', 100), ('Grade 9 Bonifacio', '#BE185D', 300), ('Grade 10 Luna', '#15803D', 200)]) {
          final id = await db.addClassList(name, color: color);
          await db.addStudent(classListId: id, studentId: '001', name: 'Ana Reyes');
          await db.customStatement('UPDATE class_lists SET changed_at = $at WHERE id = $id');
        }
      });

  Future<void> quizzes(WidgetTester tester, AppDb db) async {
    for (final (name, at, day) in [('Math Quiz 3', 100, 9), ('Science long test', 300, 6), ('Unit test', 200, 4)]) {
      final id = await seedQuiz(tester, db, name, [{...abcd, 'count': 20}]);
      await tester.runAsync(() async {
        await db.setQuizDate(id, DateTime(2026, 12, day));
        await db.customStatement('UPDATE quizzes SET changed_at = $at WHERE id = $id');
      });
    }
    // a class and a scanned sheet end the first steps; Math Quiz 3 becomes the Scanning card
    await tester.runAsync(() async {
      final cls = await db.addClassList('Grade 8 Rizal', color: '#3B82C4');
      await db.addStudent(classListId: cls, studentId: '001', name: 'Ana Reyes');
      final math = (await db.allQuizzes()).firstWhere((q) => q.name == 'Math Quiz 3');
      await db.addSheet(quizId: math.id, classListId: cls, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      await db.customStatement('UPDATE quizzes SET changed_at = 100 WHERE id = ${math.id}');
    });
  }

  testWidgets('golden: Classes, Changed newest first (light)', (tester) async {
    final db = testDb(tester);
    await classes(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen(), width: 390, height: 672);
    await expectLater(find.byType(ClassListsScreen), matchesGoldenFile('goldens/classes_sorted_changed.png'));
  });

  testWidgets('golden: Classes, Name A to Z (dark)', (tester) async {
    final db = testDb(tester);
    await classes(tester, db);
    await pumpScreen(tester, db, const ClassListsScreen(), width: 390, height: 672, brightness: Brightness.dark);
    await tester.tap(find.text('Name'));
    await settle(tester);
    await expectLater(find.byType(ClassListsScreen), matchesGoldenFile('goldens/classes_sorted_name_dark.png'));
  });

  for (final brightness in Brightness.values) {
    final dark = brightness == Brightness.dark ? '_dark' : '';
    testWidgets('golden: Home, Changed newest first (${brightness.name})', (tester) async {
      final db = testDb(tester);
      await quizzes(tester, db);
      await pumpScreen(tester, db, QuizzesScreen(today: DateTime(2026, 12, 1)), width: 390, height: 672, brightness: brightness);
      await expectLater(find.byType(QuizzesScreen), matchesGoldenFile('goldens/home_sorted_changed$dark.png'));
    });
  }
}
