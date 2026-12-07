import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/screens/class_lists_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Board ListOrder: Classes, sorted by Date (newest first) and by Name; Home has no sort strip.
void main() {
  setUpAll(loadBundledFont);

  Future<void> classes(WidgetTester tester, AppDb db) => tester.runAsync(() async {
        for (final (name, color, at) in [('Grade 8 Rizal', '#3B82C4', 100), ('Grade 9 Bonifacio', '#BE185D', 300), ('Grade 10 Luna', '#15803D', 200)]) {
          final id = await db.addClassList(name, color: color);
          await db.addStudent(classListId: id, studentId: '001', name: 'Ana Reyes');
          await db.customStatement('UPDATE class_lists SET changed_at = $at WHERE id = $id');
        }
      });

  for (final brightness in Brightness.values) {
    final dark = brightness == Brightness.dark ? '_dark' : '';
    for (final byName in [false, true]) {
      testWidgets('golden: Classes, ${byName ? 'Name A to Z' : 'Date newest first'} (${brightness.name})', (tester) async {
        final db = testDb(tester);
        await classes(tester, db);
        await pumpScreen(tester, db, const ClassListsScreen(), width: 390, height: 672, brightness: brightness);
        if (byName) {
          await tester.tap(find.text('Name'));
          await settle(tester);
        }
        await expectLater(find.byType(ClassListsScreen), matchesGoldenFile('goldens/classes_sorted_${byName ? 'name' : 'date'}$dark.png'));
      });
    }
  }
}
