import 'dart:async';
import 'dart:typed_data';

import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/read_xlsx.dart';
import 'package:bubblelibre/screens/import_check_screen.dart';
import 'package:bubblelibre/screens/import_guide_screen.dart';
import 'package:bubblelibre/screens/new_class_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

import '../data/xlsx_fixture.dart';
import 'harness.dart';
import 'import_helpers.dart';

final _rows = [
  ['ID No.', 'Surname', 'Given name'],
  ['260107', 'Cruz', 'Ben'],
  ['260112', 'Dela Cruz', 'Juan'],
  ['260104', 'Reyes', 'Ana'],
  ['', 'Nameless', 'Row'],
];

Future<void> _pumpCheck(WidgetTester tester, AppDb db, Map<String, List<List<String>>> tabs, {Set<String> removed = const {}, int digits = 6}) =>
    pumpScreen(tester, db, ImportCheckScreen(fileName: 'Malunggay list.xlsx', tabs: tabs, removedIdKeys: removed, idDigits: digits), height: 900);

void main() {
  testWidgets('check screen shows the guess, how names will look, and what is left out', (tester) async {
    await _pumpCheck(tester, testDb(tester), {'Section': _rows});
    expect(find.text('Malunggay list.xlsx has 4 rows and 3 columns'), findsOneWidget);
    expect(find.text('Cruz, Ben'), findsOneWidget);
    expect(find.text('Dela Cruz, Juan'), findsOneWidget);
    expect(find.text('1 row will be left out'), findsOneWidget);
    expect(find.text('Row 5 has no ID.'), findsOneWidget);
    expect(find.text('Add 3 students'), findsOneWidget);
    expect(find.text('Excel tab'), findsNothing); // one tab, nothing to pick
  });

  testWidgets('the teacher can change a guess and pick another tab', (tester) async {
    await _pumpCheck(tester, testDb(tester), {
      'Section': _rows,
      'Other': [
        ['Student ID', 'Name'],
        ['4217', 'Ana Reyes'],
      ],
    });
    await tester.tap(find.byType(DropdownButton<int>).at(2)); // Last name
    await settle(tester);
    await tester.tap(find.text('None').last);
    await settle(tester);
    expect(find.text('Ben'), findsOneWidget); // only the first name column is left
    await tester.tap(find.byType(DropdownButton<String>));
    await settle(tester);
    await tester.tap(find.text('Other').last);
    await settle(tester);
    expect(find.text('Reyes, Ana'), findsOneWidget);
    expect(find.text('Add 1 student'), findsOneWidget);
  });

  testWidgets('button_counts_returning', (tester) async {
    await _pumpCheck(tester, testDb(tester), {'S': _rows}, removed: {studentIdKey('260112')});
    expect(find.text('Add 3 students'), findsOneWidget);
    expect(find.text('Returning · 260112'), findsOneWidget);
  });

  testWidgets('students already on the class are shown as such and not counted', (tester) async {
    await pumpScreen(
        tester,
        testDb(tester),
        ImportCheckScreen(
            fileName: 'f.xlsx', tabs: {'S': _rows}, removedIdKeys: {studentIdKey('260104')}, existingIdKeys: {studentIdKey('260107')}),
        height: 900);
    expect(find.text('Already on the class · 260107'), findsOneWidget);
    expect(find.text('Add 2 students'), findsOneWidget); // Juan is new, Ana returns
  });

  testWidgets('a class that already has everyone has nothing to add', (tester) async {
    await pumpScreen(
        tester,
        testDb(tester),
        ImportCheckScreen(fileName: 'f.xlsx', tabs: {'S': [['ID', 'Name'], ['4217', 'Ana']]}, existingIdKeys: {studentIdKey('004217')}),
        height: 900);
    expect(find.text('No students to add'), findsOneWidget);
  });

  testWidgets('a live student keeps their name when the file has another', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('P');
      await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      return l;
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [pickedCsv('id,name\r\n4217,Someone Else\r\n4218,Ben\r\n')]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    expect(find.text('Add 1 student'), findsOneWidget);
    await tester.tap(find.text('Add 1 student'));
    await settle(tester);
    expect((await tester.runAsync(() => db.studentsIn(list)))!.map((s) => s.name), unorderedEquals(['Ana Reyes', 'Ben']));
  });

  testWidgets('id_longer_than_default_warns', (tester) async {
    await _pumpCheck(tester, testDb(tester), {
      'S': [
        ['ID', 'Name'],
        ['104000000000', 'Ana'],
        ['104000000001', 'Ben'],
      ],
    });
    expect(find.text("These IDs have 12 digits. Set quizzes for this class to 12 digits, or they won't fit the sheet."), findsOneWidget);
    expect(find.textContaining('leading zeros'), findsNothing);
  });

  testWidgets('mixed_id_lengths_warns', (tester) async {
    await _pumpCheck(tester, testDb(tester), {
      'S': [
        ['ID', 'Name'],
        ['4217', 'Ana'],
        ['004218', 'Ben'],
      ],
    });
    expect(find.textContaining('leading zeros'), findsOneWidget);
    expect(find.textContaining('digits, or they'), findsNothing);
  });

  testWidgets('nothing_saved_until_button', (tester) async {
    final db = testDb(tester);
    final list = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      return l;
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [pickedCsv('id,name\r\n004218,Ben Cruz\r\n')]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    expect(find.text('Add 1 student'), findsOneWidget);
    expect((await tester.runAsync(() => db.studentsIn(list)))!, hasLength(1));
    await tester.pageBack(); // out of the check screen
    await settle(tester);
    expect((await tester.runAsync(() => db.studentsIn(list)))!, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    await addChecked(tester);
    expect(find.text('Imported 1 student'), findsOneWidget);
    expect((await tester.runAsync(() => db.studentsIn(list)))!, hasLength(2));
  });

  testWidgets('a removed student comes back with the new name and their sheet link', (tester) async {
    final db = testDb(tester);
    final (list, id) = (await tester.runAsync(() async {
      final l = await db.addClassList('Period 3');
      final s = await db.addStudent(classListId: l, studentId: '004217', name: 'Ana Reyes');
      await db.removeStudent(s);
      return (l, s);
    }))!;
    await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [pickedCsv('id,last,first\r\n4217,Reyes,Ana Maria\r\n')]);
    await tester.tap(find.text('Import Excel'));
    await settle(tester);
    expect(find.text('Returning · 4217'), findsOneWidget);
    expect(find.text('Add 1 student'), findsOneWidget);
    await tester.tap(find.text('Add 1 student'));
    await settle(tester);
    final students = (await tester.runAsync(() => db.studentsIn(list, includeRemoved: true)))!;
    expect(students.single.id, id); // the same student, not a duplicate
    expect(students.single.removedAt, isNull);
    expect(students.single.name, 'Reyes, Ana Maria');
  });

  group('the guide', () {
    /// Edit class, with the picker answering with each of [files] in turn.
    Future<AppDb> openEdit(WidgetTester tester, List<PickedFile?> files) async {
      final db = testDb(tester);
      final list = (await tester.runAsync(() => db.addClassList('Period 3')))!;
      final left = [...files];
      await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600,
          overrides: [pickListProvider.overrideWithValue(() async => left.removeAt(0))]);
      return db;
    }

    final good = (name: 'list.xlsx', bytes: simpleXlsx([['ID', 'Name'], [4217, 'Ana Reyes']]));
    final old = (name: 'old.xls', bytes: Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0, 0, 0]));

    testWidgets('a workbook goes straight to the check screen, without the guide', (tester) async {
      await openEdit(tester, [good]);
      await tester.tap(find.text('Import Excel'));
      await waitFor(tester, find.text('Add 1 student'));
      expect(find.text('Reyes, Ana'), findsOneWidget);
      expect(find.byType(ImportGuideScreen, skipOffstage: false), findsNothing);
    });

    testWidgets('an old .xls opens the guide with the reason; another file can be chosen there', (tester) async {
      await openEdit(tester, [old, good]);
      await tester.tap(find.text('Import Excel'));
      await waitFor(tester, find.textContaining('old .xls file. Open it'));
      await settle(tester);
      await tester.tap(find.text('Choose Excel file'));
      await waitFor(tester, find.text('Add 1 student'));
    });

    testWidgets('a damaged file says so; leaving the guide imports nothing', (tester) async {
      final db = await openEdit(tester, [(name: 'x.xlsx', bytes: Uint8List.fromList([0x50, 0x4B, 3, 4, 1, 2, 3]))]);
      await tester.tap(find.text('Import Excel'));
      await waitFor(tester, find.textContaining("can't be read"));
      await settle(tester);
      await tester.pageBack();
      await settle(tester);
      expect(find.text('Edit class'), findsOneWidget);
      expect((await tester.runAsync(() => db.allStudents()))!, isEmpty);
    });

    testWidgets('a file the phone cannot open, as one only in Drive with no signal, says so', (tester) async {
      final db = testDb(tester);
      final list = (await tester.runAsync(() => db.addClassList('Period 3')))!;
      await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600,
          overrides: [pickListProvider.overrideWithValue(() async => throw PlatformException(code: 'unknown_path'))]);
      await tester.tap(find.text('Import Excel'));
      await settle(tester);
      expect(find.textContaining("This file can't be opened."), findsOneWidget);
      expect(find.text('Choose Excel file'), findsOneWidget);
    });

    testWidgets('New class: the link with no name asks for the name, not for a file', (tester) async {
      var opened = 0;
      await pumpScreen(tester, testDb(tester), const NewClassScreen(), height: 1600, overrides: [
        pickListProvider.overrideWithValue(() async {
          opened++;
          return null;
        }),
      ]);
      await tester.tap(find.text('What should the file look like?'));
      await settle(tester);
      await tester.tap(find.text('Choose Excel file'));
      await settle(tester);
      expect(find.text('Give the class a name.'), findsOneWidget);
      expect(opened, 0);
    });

    testWidgets('the link opens it with no problem shown, and its button opens the file picker', (tester) async {
      await openEdit(tester, [good]);
      await tester.tap(find.text('What should the file look like?'));
      await settle(tester);
      expect(find.text('Import your class list'), findsOneWidget);
      await tester.tap(find.text('Choose Excel file'));
      await waitFor(tester, find.text('Add 1 student'));
    });

    testWidgets('a file that is slow to open says so, and the class cannot be closed meanwhile', (tester) async {
      final answer = Completer<PickedFile?>();
      final db = testDb(tester);
      final list = (await tester.runAsync(() => db.addClassList('Period 3')))!;
      await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [pickListProvider.overrideWithValue(() => answer.future)]);
      await tester.tap(find.text('Import Excel'));
      await waitFor(tester, find.text('Opening file…')); // it spins, so nothing settles
      await tester.tap(find.byTooltip('Close'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 1));
      answer.complete(good);
      await waitFor(tester, find.text('Add 1 student'));
      expect(find.text('Opening file…'), findsNothing);
      await tester.pageBack();
      await settle(tester);
      expect(find.text('Edit class'), findsOneWidget);
    });

    testWidgets('two quick taps open one file picker', (tester) async {
      var opened = 0;
      final answer = Completer<PickedFile?>();
      final db = testDb(tester);
      final list = (await tester.runAsync(() => db.addClassList('Period 3')))!;
      await pumpScreen(tester, db, await editingClass(tester, db, list), height: 1600, overrides: [
        pickListProvider.overrideWithValue(() {
          opened++;
          return answer.future;
        }),
      ]);
      await tester.tap(find.text('Import Excel'));
      await tester.tap(find.text('Import Excel'), warnIfMissed: false);
      await waitFor(tester, find.text('Opening file…'));
      await tester.tap(find.text('Import Excel'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 1));
      expect(opened, 1);
      answer.complete(null);
      await settle(tester);
      await tester.tap(find.text('Import Excel')); // cancelled: it can be opened again
      await settle(tester);
      expect(opened, 2);
    });

    testWidgets('the blank template is shared as a workbook that reads back empty', (tester) async {
      String? name;
      List<int>? bytes;
      final db = testDb(tester);
      await pumpScreen(tester, db, await editingClass(tester, db, (await tester.runAsync(() => db.addClassList('P')))!), height: 1600, overrides: [
        shareTemplateProvider.overrideWithValue((b, n) async {
          bytes = b;
          name = n;
          return ShareResultStatus.success;
        }),
      ]);
      await tester.tap(find.text('What should the file look like?'));
      await settle(tester);
      await tester.tap(find.text('Get a blank template'));
      await settle(tester);
      expect(name, endsWith('.xlsx'));
      expect(readXlsx(Uint8List.fromList(bytes!)).values.single.single, ['Student ID', 'Last name', 'First name']);
    });
  });

  testWidgets('Name, Last name and First name are always there, so unknown headings can be set by hand (review finding 9)', (tester) async {
    await _pumpCheck(tester, testDb(tester), {
      'S': [
        ['ID', 'Apellido', 'Nombre'],
        ['123456', 'Dela Cruz', 'Juan'],
        ['123457', 'Reyes', 'Ana'],
      ],
    });
    expect(find.byType(DropdownButton<int>), findsNWidgets(4));
    expect(find.text('Cruz, Dela'), findsOneWidget); // the guess is Apellido as the name
    await tester.tap(find.byType(DropdownButton<int>).at(2)); // Last name
    await settle(tester);
    await tester.tap(find.text('Apellido').last);
    await settle(tester);
    await tester.tap(find.byType(DropdownButton<int>).at(3)); // First name
    await settle(tester);
    await tester.tap(find.text('Nombre').last);
    await settle(tester);
    expect(find.text('Dela Cruz, Juan'), findsOneWidget);
    expect(find.text('Reyes, Ana'), findsOneWidget);
  });

  testWidgets('a duplicate is listed with its row number and the reason', (tester) async {
    await _pumpCheck(tester, testDb(tester), {
      'S': [
        ['ID', 'Name'],
        ['123456', 'Ana'],
        ['123457', 'Ben'],
        ['0123456', 'Ana Again'],
      ],
    });
    expect(find.text('Row 4: ID 0123456 is used more than once. Only its first row is added.'), findsOneWidget);
  });

  testWidgets('IDs over 12 digits: the sheet cannot fit them, and Set quizzes is not suggested', (tester) async {
    await _pumpCheck(tester, testDb(tester), {
      'S': [
        ['ID', 'Name'],
        ['1234567890123', 'Ana'],
      ],
    });
    expect(find.text("These IDs have 13 digits. The answer sheet has room for at most 12, so they won't fit."), findsOneWidget);
    expect(find.textContaining('Set quizzes'), findsNothing);
  });

  testWidgets('IDs of 7 to 12 digits still say to set quizzes to that length', (tester) async {
    await _pumpCheck(tester, testDb(tester), {
      'S': [
        ['ID', 'Name'],
        ['12345678', 'Ana'],
      ],
    });
    expect(find.textContaining('Set quizzes for this class to 8 digits'), findsOneWidget);
  });

  testWidgets('IDs that are also in another class are said so, and do not block the import', (tester) async {
    await pumpScreen(
        tester,
        testDb(tester),
        ImportCheckScreen(
          fileName: 'list.xlsx',
          tabs: {
            'S': [
              ['ID', 'Name'],
              ['000012', 'Ana'],
              ['000013', 'Ben'],
              ['000014', 'Cy'],
            ],
          },
          otherClasses: {
            'Grade 8 Narra': {studentIdKey('12'), studentIdKey('13')},
            'Grade 8 Lim': {studentIdKey('99')},
          },
        ),
        height: 900);
    expect(find.text("2 of these IDs are also in Grade 8 Narra. That's fine. When a quiz has both classes, the app asks which class if the names differ."), findsOneWidget);
    expect(find.textContaining('Grade 8 Lim'), findsNothing); // no overlap with that class
    expect(find.text('Add 3 students'), findsOneWidget);
  });

  testWidgets('no notice when no ID is in another class', (tester) async {
    await pumpScreen(
        tester,
        testDb(tester),
        ImportCheckScreen(fileName: 'list.xlsx', tabs: const {
          'S': [
            ['ID', 'Name'],
            ['000012', 'Ana'],
          ],
        }, otherClasses: {'Grade 8 Narra': {studentIdKey('99')}}),
        height: 900);
    expect(find.textContaining('also in'), findsNothing);
  });

  testWidgets('the guide says school-wide IDs and numbers that restart in each class both work', (tester) async {
    await pumpScreen(tester, testDb(tester), const ImportGuideScreen());
    expect(find.textContaining('School-wide IDs or numbers that restart in each class both work.'), findsOneWidget);
  });
}
