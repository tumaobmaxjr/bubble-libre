import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/class_lists_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBundledFont);

  testWidgets('make a class list, then rename it', (tester) async {
    final db = testDb(tester);
    await pumpScreen(tester, db, const ClassListsScreen());
    expect(find.textContaining('No class lists yet'), findsOneWidget);
    await expectGuidelines(tester);

    await tester.tap(find.text('New class list'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Grade 8 Rizal');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.byType(ClassListScreen), findsOneWidget);
    expect(find.text('Grade 8 Rizal'), findsOneWidget);
    expect(find.text('No students yet'), findsOneWidget);

    await tester.tap(find.byTooltip('Rename'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Grade 8 Rizal B');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Grade 8 Rizal B'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.text('Grade 8 Rizal B'), findsOneWidget);
    expect(find.text('0 students'), findsOneWidget);
  });

  testWidgets('class lists and a class list meet the guidelines in dark mode', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final id = await db.addClassList('Period 3');
      await db.addStudent(classListId: id, studentId: '004217', name: 'Ana Reyes');
      return id;
    }))!;
    await pumpScreen(tester, db, const ClassListsScreen(), brightness: Brightness.dark);
    await expectGuidelines(tester);
    await pumpScreen(tester, db, ClassListScreen(classListId: list), brightness: Brightness.dark);
    await expectGuidelines(tester);
  });

  testWidgets('add a student; the same ID twice is refused', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() => db.addClassList('Period 3')))!;
    await pumpScreen(tester, db, ClassListScreen(classListId: list));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Add student'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Student ID'), '004217');
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Ana Reyes');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, 'Add student')));
      await settle(tester);
    }
    expect(find.text('004217 is already on this list.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Ana Reyes'), findsOneWidget);
    expect(find.text('004217'), findsOneWidget);
    expect(find.text('1 student'), findsOneWidget);
    await expectGuidelines(tester);
  });

  testWidgets('Import CSV adds students and lists every row it did not import', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      return l;
    }))!;
    await pumpScreen(tester, db, ClassListScreen(classListId: list), overrides: [
      pickCsvProvider.overrideWithValue(
          () async => 'id,name\r\n004217,Ana Reyes\r\n004218,"Cruz, Ben"\r\n\r\n004219,Carla\r\n004219,Carla\r\n'),
    ]);
    await tester.tap(find.text('Import CSV'));
    await settle(tester);
    expect(find.text('Imported 2 students'), findsOneWidget);
    expect(find.text('Already on the list: 004217, 004219'), findsOneWidget);
    expect(find.text('No ID in row 4'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Cruz, Ben'), findsOneWidget);
    expect(find.text('3 students'), findsOneWidget);
  });
}
