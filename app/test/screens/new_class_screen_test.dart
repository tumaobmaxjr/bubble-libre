import 'dart:io';

import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:bubblelibre/screens/class_list_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:bubblelibre/widgets/board_icons.dart';
import 'package:bubblelibre/widgets/class_dot.dart';
import 'package:bubblelibre/widgets/delete_class_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'import_helpers.dart';

const _tall = 1100.0;

Finder _name() => find.byKey(const ValueKey('class-name'));
Finder _hex() => find.byKey(const ValueKey('class-hex'));

/// Opens the screen from a page, so popping it can be seen.
Future<void> _open(WidgetTester tester, AppDb db, {int classCount = 0, String? csv}) async {
  await pumpScreen(
    tester,
    db,
    Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NewClassScreen(classCount: classCount))),
      child: const Text('Classes'),
    )),
    height: _tall,
    overrides: [pickedCsv(csv)],
  );
  await tester.tap(find.text('Classes'));
  await settle(tester);
}

Finder swatchTicks() => find.byWidgetPredicate((w) => w is BoardIcon && w.strokeWidth == 2.6);

FilledButton _create(WidgetTester tester) => tester.widget<FilledButton>(find.ancestor(of: find.text('Create class'), matching: find.byType(FilledButton)));

void main() {
  setUpAll(loadBundledFont);

  test('the palette is the canvas\'s ten colours', () {
    expect(classPalette, const {
      'Moss': '#3E8E5E', 'Sky': '#3A7BD5', 'Violet': '#6E5BD0', 'Cyan': '#2A9FC0', 'Plum': '#8E57B5',
      'Teal': '#1F8F8F', 'Brown': '#7B5A43', 'Olive': '#7A8B2E', 'Navy': '#2E4A7A', 'Slate': '#6B7480',
    });
  });

  group('classColor', () {
    test('is the stored colour', () {
      expect(classColor(const ClassList(id: 3, name: 'A', color: '#123ABC')), const Color(0xFF123ABC));
    });

    test('a class with no colour picks from the palette by id', () {
      expect(classColor(const ClassList(id: 10, name: 'A')), const Color(0xFF3E8E5E));
      expect(classColor(const ClassList(id: 11, name: 'A')), const Color(0xFF3A7BD5));
      expect(classColor(const ClassList(id: 19, name: 'A')), const Color(0xFF6B7480));
    });

    test('a bad colour, as from an edited backup, falls back to the same pick and does not throw', () {
      expect(classColor(const ClassList(id: 11, name: 'A', color: 'oops')), classColor(const ClassList(id: 11, name: 'A')));
    });

    test('a class with no colour keeps the same colour across restarts', () async {
      final dir = Directory.systemTemp.createTempSync('bl_colour');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/app.sqlite');
      var db = AppDb.open(file);
      await db.addClassList('Zeta');
      final id = await db.addClassList('Alpha');
      final before = classColor(await db.getClassList(id));
      await db.close();

      db = AppDb.open(file);
      addTearDown(db.close);
      await db.addClassList('Beta'); // other classes coming or going must not shift it
      expect(classColor(await db.getClassList(id)), before);
      expect((await db.getClassList(id)).color, isNull);
    });
  });

  testWidgets('create a class with a custom colour', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    expect(_create(tester).onPressed, isNull); // no name yet
    await tester.enterText(_name(), '  Grade 8 Sampaguita ');
    await tester.enterText(_hex(), '#12ab9f');
    await settle(tester);
    expect(find.text('Grade 8 Sampaguita'), findsOneWidget); // the preview, the name beside its dot
    final preview = tester.widget<ClassDot>(find.byType(ClassDot).last);
    expect(classColor(preview.c), const Color(0xFF12AB9F));

    await tester.tap(find.text('Create class'));
    await settle(tester);
    expect(find.text('Classes'), findsOneWidget); // popped
    final c = (await tester.runAsync(db.allClassLists))!.single;
    expect(c.name, 'Grade 8 Sampaguita');
    expect(c.color, '#12AB9F');
  });

  testWidgets('a hex typed without its # is understood', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    await tester.enterText(_name(), 'A');
    await tester.enterText(_hex(), '12ab9f');
    await settle(tester);
    await tester.tap(find.text('Create class'));
    await settle(tester);
    expect((await tester.runAsync(db.allClassLists))!.single.color, '#12AB9F');
  });

  testWidgets('an invalid hex cannot be saved', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    await tester.enterText(_name(), 'Grade 8');
    await tester.enterText(_hex(), '#12');
    await settle(tester);
    expect(find.text('Type a colour like #1F8F8F.'), findsOneWidget);
    expect(_create(tester).onPressed, isNull);
    await tester.tap(find.text('Create class'), warnIfMissed: false);
    await settle(tester);
    expect(await tester.runAsync(db.allClassLists), isEmpty);
    await tester.tap(find.text('Type names'), warnIfMissed: false); // nor by the other ways out
    await settle(tester);
    expect(await tester.runAsync(db.allClassLists), isEmpty);
  });

  testWidgets('a swatch sets the colour and the hex; only the chosen one is marked', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    await tester.tap(find.bySemanticsLabel('Brown'));
    await settle(tester);
    expect(tester.widget<TextField>(_hex()).controller!.text, '#7B5A43');
    expect(swatchTicks(), findsOneWidget);
    await tester.enterText(_hex(), '#123456');
    await settle(tester);
    expect(swatchTicks(), findsNothing); // no swatch is that colour
  });

  testWidgets('the hue slider changes the colour', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    final before = tester.widget<TextField>(_hex()).controller!.text;
    await tester.tap(find.byType(Slider));
    await settle(tester);
    final after = tester.widget<TextField>(_hex()).controller!.text;
    expect(after, isNot(before));
    expect(isClassColor(after), isTrue);
    expect(classColor(tester.widget<ClassDot>(find.byType(ClassDot).last).c), hexColor(after));
  });

  testWidgets('each new class starts on the next colour', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, classCount: 11);
    expect(tester.widget<TextField>(_hex()).controller!.text, classPalette['Sky']);
  });

  testWidgets('Type names makes the class and opens it to add students', (tester) async {
    final db = testDb(tester);
    await _open(tester, db);
    await tester.enterText(_name(), 'Grade 8');
    await settle(tester);
    await tester.tap(find.text('Type names'));
    await settle(tester);
    expect(find.text('Edit class'), findsOneWidget); // with Add student showing
    expect(find.byType(AddStudentSheet), findsOneWidget);
    expect((await tester.runAsync(db.allClassLists))!.single.color, isNotNull);
  });

  testWidgets('Import Excel makes the class with its students and colour', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, csv: 'student_id,name\n004217,Ana Reyes\n');
    await tester.enterText(_name(), 'Grade 8');
    await settle(tester);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    expect(await tester.runAsync(db.allClassLists), isEmpty); // nothing is made until the check screen's button
    await chooseAndAdd(tester);
    expect(find.text('Imported 1 student'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.byType(ClassListScreen), findsOneWidget);
    final c = (await tester.runAsync(db.allClassLists))!.single;
    expect((await tester.runAsync(() => db.studentsIn(c.id)))!.single.studentId, '004217');
  });

  testWidgets('a CSV with no students, or none picked, leaves no class behind', (tester) async {
    final db = testDb(tester);
    await _open(tester, db, csv: 'student_id,name\n');
    await tester.enterText(_name(), 'Grade 8');
    await settle(tester);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await chooseFile(tester);
    expect(find.text('No students to add'), findsOneWidget);
    expect(await tester.runAsync(db.allClassLists), isEmpty);
  });

  group('Edit class', () {
    /// A class of Ana (004217), Ben (004218) and Cy (004219, removed); returns (class, Ana, Cy).
    Future<(ClassList, int, int)> seedEdit(WidgetTester tester, AppDb db) async => (await tester.runAsync(() async {
          final id = await db.addClassList('Grade 8 Malunggay');
          final ana = await db.addStudent(classListId: id, studentId: '004217', name: 'Ana Reyes');
          await db.addStudent(classListId: id, studentId: '004218', name: 'Ben Cruz');
          final cy = await db.addStudent(classListId: id, studentId: '004219', name: 'Cy Lim');
          await db.removeStudent(cy);
          return ((await db.getClassList(id)), ana, cy);
        }))!;

    Future<void> openEdit(WidgetTester tester, AppDb db, ClassList c) async {
      await pumpScreen(tester, db, NewClassScreen(editing: c), height: 1600);
    }

    Finder field(String label) => find.descendant(of: find.byType(BottomSheet), matching: labelled(label));

    Future<void> openSheet(WidgetTester tester, String name) async {
      await tester.tap(find.byTooltip('Edit $name'));
      await settle(tester);
    }

    testWidgets('edit_class_lists_students_with_search', (tester) async {
      final db = testDb(tester);
      final (c, _, _) = await seedEdit(tester, db);
      await openEdit(tester, db, c);
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.textContaining('Students · 2'), findsOneWidget); // Cy is removed
      expect(find.text('Reyes, Ana'), findsOneWidget);
      expect(find.text('Lim, Cy'), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('student-search')), '4218');
      await settle(tester);
      expect(find.text('Cruz, Ben'), findsOneWidget);
      expect(find.text('Reyes, Ana'), findsNothing);
      await expectGuidelines(tester);
      await openSheet(tester, 'Cruz, Ben');
      await expectGuidelines(tester); // the edit sheet too
    });

    testWidgets('Add student and Import Excel come before the first row of 40, which is numbered', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() async {
        final id = await db.addClassList('Big');
        for (var i = 1; i <= 40; i++) {
          await db.addStudent(classListId: id, studentId: '${100000 + i}', name: 'Sam S${i.toString().padLeft(2, '0')}');
        }
        return db.getClassList(id);
      }))!;
      await pumpScreen(tester, db, NewClassScreen(editing: c), height: 1600, width: 390); // the name and colour come first
      final label = tester.getTopLeft(find.text('Students · 40 · by last name')).dy;
      final add = tester.getTopLeft(find.text('Add student')).dy, import = tester.getTopLeft(find.text('Import Excel')).dy;
      final search = tester.getTopLeft(find.byKey(const ValueKey('student-search'))).dy;
      final first = tester.getTopLeft(find.text('S01, Sam')).dy;
      expect([label, add, search, first], orderedEquals([label, add, search, first]..sort()));
      expect(add, import);
      expect(find.text('No.'), findsOneWidget);
      expect(find.text('Edit · Remove'), findsOneWidget);
      expect(find.text('40 students · scroll to see all'), findsOneWidget);
      expect(find.text('A'), findsNothing); // no letter headers
      await expectLater(find.byType(NewClassScreen), matchesGoldenFile('goldens/edit_class_40_students.png'));
      await tester.scrollUntilVisible(find.text('S40, Sam'), 100, scrollable: find.descendant(of: find.byWidgetPredicate((w) => w is ListView && w.shrinkWrap), matching: find.byType(Scrollable)));
      expect(find.text('40'), findsOneWidget);
    });

    testWidgets('the scroll line is only there when the list scrolls; an empty class says so', (tester) async {
      final db = testDb(tester);
      final (empty, three) = (await tester.runAsync(() async {
        final e = await db.addClassList('Empty');
        final t = await db.addClassList('Three');
        for (var i = 1; i <= 3; i++) {
          await db.addStudent(classListId: t, studentId: '10000$i', name: 'Sam S0$i');
        }
        return (await db.getClassList(e), await db.getClassList(t));
      }))!;
      await pumpScreen(tester, db, NewClassScreen(editing: empty), height: 1600);
      expect(find.text('No students yet.'), findsOneWidget);
      expect(find.textContaining('scroll to see all'), findsNothing);
      await pumpScreen(tester, db, NewClassScreen(editing: three), height: 1600);
      expect(find.textContaining('scroll to see all'), findsNothing);
    });

    testWidgets('a search with no hit says No student matches, and no scroll line', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() async {
        final id = await db.addClassList('Three');
        await db.addStudent(classListId: id, studentId: '100001', name: 'Sam S01');
        return db.getClassList(id);
      }))!;
      await pumpScreen(tester, db, NewClassScreen(editing: c), height: 1600);
      await tester.enterText(find.byKey(const ValueKey('student-search')), 'zzz');
      await settle(tester);
      expect(find.text('No student matches.'), findsOneWidget);
      expect(find.textContaining('scroll to see all'), findsNothing);
    });

    testWidgets('on a 640 phone the list leaves room for the page to scroll', (tester) async {
      final db = testDb(tester);
      final c = (await tester.runAsync(() async {
        final id = await db.addClassList('Big');
        for (var i = 1; i <= 40; i++) {
          await db.addStudent(classListId: id, studentId: '${100000 + i}', name: 'Sam S${i.toString().padLeft(2, '0')}');
        }
        return db.getClassList(id);
      }))!;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300); // the keyboard
      addTearDown(tester.view.resetViewInsets);
      await pumpScreen(tester, db, NewClassScreen(editing: c), height: 640);
      final list = find.byWidgetPredicate((w) => w is ListView && w.shrinkWrap);
      await tester.scrollUntilVisible(find.text('S01, Sam'), 200, scrollable: find.byType(Scrollable).first);
      expect(tester.getSize(list).height, lessThan(400));
      expect(tester.getSize(list).height, greaterThanOrEqualTo(200));
    });

    testWidgets('edit_student_changes_name_and_id', (tester) async {
      final db = testDb(tester);
      final (c, ana, _) = await seedEdit(tester, db);
      await openEdit(tester, db, c);
      await openSheet(tester, 'Reyes, Ana');
      await tester.enterText(field('Name'), 'Ana Reyes-Lim');
      await tester.enterText(field('Student ID'), '004299');
      await tester.tap(find.text('Save').last);
      await settle(tester);
      final s = (await tester.runAsync(() => db.studentsIn(c.id)))!.firstWhere((s) => s.id == ana);
      expect((s.name, s.studentId), ('Ana Reyes-Lim', '004299'));
      expect(find.text('Reyes-Lim, Ana'), findsOneWidget);
    });

    testWidgets('edit_id_keeps_sheet_and_close_discards_name_and_colour', (tester) async {
      final db = testDb(tester);
      final (c, ana, _) = await seedEdit(tester, db);
      final sheet = (await tester.runAsync(() async {
        final q = await createQuiz(db, {'name': 'Quiz', 'paper': 'a4', 'student_id_digits': 6, 'sections': [{...abcd, 'count': 5}]});
        await db.setQuizClasses(q, [c.id]);
        return db.addSheet(quizId: q, classListId: c.id, studentRowId: ana, responsesJson: '{"student_id":"004217"}', flagsJson: '[]', resolvedJson: '{}');
      }))!;
      await pumpScreen(tester, db, Builder(builder: (context) => TextButton(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NewClassScreen(editing: c))),
        child: const Text('Open'),
      )), height: 1600);
      await tester.tap(find.text('Open'));
      await settle(tester);
      expect(find.text('Name and colour change when you save'), findsOneWidget);
      await tester.enterText(_name(), 'Renamed');
      await tester.tap(find.bySemanticsLabel('Plum'));
      await openSheet(tester, 'Reyes, Ana');
      await tester.enterText(field('Student ID'), '004299');
      await tester.tap(find.text('Save').last);
      await settle(tester);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      final kept = (await tester.runAsync(() async => (await db.getClassList(c.id), (await db.sheetsOfClass(c.id)).single)))!;
      expect((kept.$1.name, kept.$1.color), (c.name, c.color)); // closed without Save
      expect((kept.$2.id, kept.$2.studentRowId), (sheet, ana)); // the sheet followed the student
      expect((await tester.runAsync(() => db.studentsIn(c.id)))!.firstWhere((s) => s.id == ana).studentId, '004299'); // saved at once
    });

    testWidgets('edit_id_digits_only', (tester) async {
      final db = testDb(tester);
      final (c, _, _) = await seedEdit(tester, db);
      await openEdit(tester, db, c);
      await openSheet(tester, 'Reyes, Ana');
      await tester.enterText(field('Student ID'), '12ab-3');
      expect(tester.widget<TextField>(field('Student ID')).controller!.text, '123');
    });

    testWidgets('edit_to_taken_id_shows_who', (tester) async {
      final db = testDb(tester);
      final (c, ana, _) = await seedEdit(tester, db);
      await openEdit(tester, db, c);
      await openSheet(tester, 'Reyes, Ana');
      await tester.enterText(field('Student ID'), '004218');
      await tester.tap(find.text('Save').last);
      await settle(tester);
      expect(find.text('004218 is Cruz, Ben\'s ID.'), findsOneWidget);
      expect((await tester.runAsync(() => db.studentsIn(c.id)))!.firstWhere((s) => s.id == ana).studentId, '004217');
    });

    testWidgets('edit_to_removed_id_blocked_with_message', (tester) async {
      final db = testDb(tester);
      final (c, ana, _) = await seedEdit(tester, db);
      await openEdit(tester, db, c);
      await openSheet(tester, 'Reyes, Ana');
      await tester.enterText(field('Student ID'), '004219');
      await tester.tap(find.text('Save').last);
      await settle(tester);
      expect(find.text('004219 was Lim, Cy\'s ID, and they were removed. Add them back instead.'), findsOneWidget);
      expect((await tester.runAsync(() => db.studentsIn(c.id)))!.firstWhere((s) => s.id == ana).studentId, '004217');
    });

    testWidgets('delete_this_class_opens_sheet', (tester) async {
      final db = testDb(tester);
      final (c, _, _) = await seedEdit(tester, db);
      await openEdit(tester, db, c);
      await tester.tap(find.text('Delete this class'));
      await settle(tester);
      expect(find.byType(DeleteClassSheet), findsOneWidget);
    });
  });

  for (final (brightness, golden) in [(Brightness.light, 'new_class_screen'), (Brightness.dark, 'new_class_screen_dark')]) {
    testWidgets('New class meets the guidelines and looks right: $golden', (tester) async {
      final db = testDb(tester);
      await pumpScreen(tester, db, const NewClassScreen(classCount: 5), height: _tall, brightness: brightness);
      await tester.enterText(_name(), 'Grade 8 Sampaguita');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await expectGuidelines(tester);
      await expectLater(find.byType(NewClassScreen), matchesGoldenFile('goldens/$golden.png'));
    });
  }
}
