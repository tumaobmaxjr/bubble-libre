import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/gradebook.dart';
import 'package:bubblelibre/data/gradebook_xlsx.dart';
import 'package:bubblelibre/data/read_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

import 'gradebook_fixture.dart';
import 'openpyxl.dart';

final _now = DateTime(2026, 12, 4);

final String? _soffice = ['soffice', 'libreoffice'].where((c) => Process.runSync('which', [c]).exitCode == 0).firstOrNull;

void main() {
  late AppDb db;
  setUp(() => db = AppDb.memory());
  tearDown(() => db.close());

  Future<Uint8List> file({String? school = 'San Isidro National High School', String? teacher = 'Ms. Lourdes Reyes'}) async =>
      Uint8List.fromList(await gradebookXlsx(await gradebooks(db), school: school, teacher: teacher, now: _now));

  /// A tab's rows without trailing empty cells.
  List<List<String>> rows(Uint8List bytes, [String? tab]) {
    final tabs = readXlsx(bytes);
    return [
      for (final row in tab == null ? tabs.values.single : tabs[tab]!) row.sublist(0, row.lastIndexWhere((c) => c != '') + 1)
    ];
  }

  String part(Uint8List bytes, String name) => utf8.decode(ZipDecoder().decodeBytes(bytes, verify: true).findFile(name)!.readBytes()!);

  /// The `<c>` element at [at] on the first tab.
  String cell(Uint8List bytes, String at) =>
      RegExp('<c r="$at"[^>]*?(/>|>.*?</c>)').firstMatch(part(bytes, 'xl/worksheets/sheet1.xml'))![0]!;

  List<String> line(List<List<String>> all, String label) => all.singleWhere((r) => r.isNotEmpty && r.first == label);

  group('locked', () {
    setUp(() => boardFixture(db));
    const note = 'Made by BubbleLibre. To change a score, change it in the app; this file is rewritten each time.';
    Future<Uint8List> book({required bool locked}) async =>
        Uint8List.fromList(await gradebookXlsx(await gradebooks(db), now: _now, locked: locked));

    test('every tab is protected without a password, and starts with the note', () async {
      final bytes = await book(locked: true);
      final sheets = ZipDecoder().decodeBytes(bytes).files.where((f) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name)).toList();
      expect(sheets, isNotEmpty);
      for (final f in sheets) {
        final xml = utf8.decode(f.readBytes()!);
        final tag = RegExp('<sheetProtection[^>]*>').firstMatch(xml)![0]!;
        expect(tag, startsWith('<sheetProtection sheet="1"'));
        expect(tag, isNot(contains('password')));
        expect(tag, isNot(contains('selectLockedCells="1"')));
        expect(tag, isNot(contains('selectUnlockedCells="1"')));
        expect(xml.indexOf('<sheetProtection'), greaterThan(xml.indexOf('</sheetData>')));
      }
      expect(rows(bytes).take(2), [[note], ['Grade 8 Rizal']]); // A1 the note, A2 the title, B1 and B2 empty
    });

    test('is the unlocked tab one row lower', () async {
      final un = await book(locked: false), lo = await book(locked: true);
      int split(Uint8List b) => int.parse(RegExp(r'ySplit="(\d+)"').firstMatch(part(b, 'xl/worksheets/sheet1.xml'))![1]!);
      expect(split(lo), split(un) + 1);
      expect(rows(lo).skip(1), rows(un));
    });

    test('unlocked has neither', () async {
      final bytes = await book(locked: false);
      expect(part(bytes, 'xl/worksheets/sheet1.xml'), isNot(contains('sheetProtection')));
      expect(rows(bytes).first, ['Grade 8 Rizal']);
      expect(part(bytes, 'xl/worksheets/sheet1.xml'), contains('<row r="1"><c r="A1" s="2"'));
    });
  });

  group('the board fixture', () {
    setUp(() => boardFixture(db));

    test('layout', () async {
      final all = rows(await file());
      expect(all.take(7), [
        ['Grade 8 Rizal'],
        ['School', 'San Isidro National High School'],
        ['Teacher', 'Ms. Lourdes Reyes'],
        ['Exported on', 'December 4, 2026'],
        [
          'Notes',
          "Each score is the try that counts. Missed counts as 0 once the class's quiz is Done. Excused, Exempt and Not on the list yet are left out of the average. A cell that is To check or No key yet has no score, and that student has no average yet."
        ],
        ['To check', '1 score on Math Quiz 3 is still to check. Check it in the app, then export again for final grades.'],
        <String>[],
      ]);
      expect(all.sublist(7, 12), [
        ['Quiz date', '', '', 'Oct 24, 2026', 'Nov 4, 2026', 'Nov 18, 2026', 'Oct 24, 2026', 'Nov 4, 2026', 'Nov 18, 2026'],
        ['Out of', '', '', '20', '20', '25'],
        ['Pass mark', '', '', '75', '75', '75', '75', '75', '75', '75'],
        ['Retake', '', '', '', 'Highest try', '', '', 'Highest try'],
        ['Status', '', '', 'Done', 'Done', '1 to check', 'Done', 'Done', '1 to check'],
      ]);
      expect(all[12], [
        'Last name', 'First name', 'Student ID', 'Math Quiz 1', 'Math Quiz 2', 'Math Quiz 3', //
        'Math Quiz 1 %', 'Math Quiz 2 %', 'Math Quiz 3 %', 'Average', 'Result'
      ]);
      expect(all[13], ['Aquino', 'Leo', '136512090014', '18', '16', '21', '90', '80', '84', '85', 'Passed']);
      expect(all[15], ['Cruz', 'Jomar', '136512090033', 'Excused', '15', 'To check', 'Excused', '75', 'To check', 'To check', 'To check']);
    });

    test('cells', () async {
      final bytes = await file();
      // Dela Cruz is row 17: Missed counted as 0, banded
      expect(cell(bytes, 'E17'), '<c r="E17" s="17"><v>0</v></c>');
      expect(cell(bytes, 'H17'), '<c r="H17" s="15"><v>0</v></c>');
      for (final at in ['F16', 'I16', 'J16', 'K16']) {
        expect(cell(bytes, at), allOf(contains('s="13"'), contains('>To check<')), reason: at);
      }
      expect(cell(bytes, 'D19'), allOf(contains('s="19"'), contains('>Not on the list yet<')));
      expect(cell(bytes, 'D15'), '<c r="D15" s="9"><v>12</v></c>'); // below pass, banded
      expect(cell(bytes, 'D14'), '<c r="D14" s="7"><v>18</v></c>');
      expect(cell(bytes, 'J14'), '<c r="J14" s="5"><v>85</v></c>');
      expect(cell(bytes, 'F12'), contains('s="22"')); // Status: 1 to check, yellow and right-aligned
      expect(part(bytes, 'xl/worksheets/sheet1.xml'), contains('</sheetData><ignoredErrors><ignoredError sqref="C1:C1048576" numberStoredAsText="1"/></ignoredErrors>'));
    });

    test('removed section', () async {
      final all = rows(await file());
      final at = all.indexWhere((r) => r.isNotEmpty && r.first == 'Removed from the class: only quizzes with their sheet are shown');
      expect(all[at - 1], isEmpty);
      expect(all[at + 1], ['Villanueva', 'Carlo', '136512090081', '14', '', '', '70', '', '', '70', 'Below']);
      expect(all, hasLength(at + 2));
    });

    test('frozen and sized, no read-only flag', () async {
      final bytes = await file();
      final xml = part(bytes, 'xl/worksheets/sheet1.xml');
      expect(xml, allOf(contains('xSplit="3"'), contains('ySplit="13"'), contains('topLeftCell="D14"')));
      expect(xml, contains('<col min="1" max="1" width="12" customWidth="1"/>'));
      expect(xml, contains('<col min="3" max="3" width="15" customWidth="1"/>'));
      expect(xml, contains('<col min="9" max="9" width="12" customWidth="1"/>'));
      expect(xml, contains('<col min="11" max="11" width="10" customWidth="1"/>'));
      expect(xml, contains('<row r="13" ht="30" customHeight="1">'));
      // the frozen title block is small: the title keeps its height, the rows under it take Excel's 15 points
      expect(xml, contains('<row r="1"><c'));
      for (var r = 2; r <= 12; r++) {
        expect(xml, contains('<row r="$r" ht="15" customHeight="1">'));
      }
      expect(xml, contains('<row r="14"><c'));
      expect(part(bytes, 'xl/workbook.xml'), isNot(contains('fileSharing')));
    });
  });

  test('no Retake row without retakes, and blank school and teacher keep their labels', () async {
    final cls = await db.addClassList('Grade 8');
    await sheet(db, await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1)), cls, await student(db, cls, '004217', 'Ana Reyes'), 20);
    final all = rows(await file(school: '  ', teacher: null));
    expect(all.where((r) => r.firstOrNull == 'Retake'), isEmpty);
    expect(all.sublist(1, 3), [['School'], ['Teacher']]);
  });

  test('ids stay text', () async {
    final cls = await db.addClassList('Grade 8');
    await student(db, cls, '004217', '=HYPERLINK("x")');
    await student(db, cls, '136512090014', 'Zed, A very long first name that goes past thirty characters');
    final bytes = await file();
    final all = rows(bytes);
    expect(all.map((r) => r.take(3).toList()), containsAll([
      ['=HYPERLINK("x")', '', '004217'],
      ['Zed', 'A very long first name that goes past thirty characters', '136512090014'],
    ]));
    final xml = part(bytes, 'xl/worksheets/sheet1.xml');
    expect(xml, isNot(contains('<f>')));
    expect(xml, contains('<is><t xml:space="preserve">004217</t></is>'));
    expect(xml, contains('<col min="2" max="2" width="30" customWidth="1"/>'));
  });

  test('no quiz class', () async {
    final cls = await db.addClassList('Grade 8');
    await student(db, cls, '004217', 'Ana Reyes');
    final all = rows(await file());
    expect(all[5], ['No quiz has sheets from this class yet.']);
    expect(all.sublist(6), [<String>[], ['Last name', 'First name', 'Student ID'], ['Reyes', 'Ana', '004217']]);
  });

  test('problem lines: no key, not matched, not taken, unreadable', () async {
    final cls = await db.addClassList('Grade 8');
    final ana = await student(db, cls, '004217', 'Ana Reyes');
    await student(db, cls, '004218', 'Ben Cruz');
    final q1 = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1));
    await sheet(db, q1, cls, ana, 20);
    await sheet(db, q1, cls, null, 3);
    final q2 = await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2), key: false);
    await sheet(db, q2, cls, ana, 20);
    await sheet(db, q2, cls, null, 20, flagged: true);
    await quiz(db, 'Quiz 3', cls, DateTime(2026, 9, 3));
    await quiz(db, 'Quiz 4', cls, DateTime(2026, 9, 4));
    await db.customStatement("UPDATE quizzes SET template_json = 'x' WHERE id = ?", [await quiz(db, 'Quiz 5', cls, DateTime(2026, 9, 5))]);
    final all = rows(await file());
    expect(all.sublist(5, all.indexWhere((r) => r.isEmpty)), [
      ['To check', '2 scores on 2 quizzes are still to check. Check them in the app, then export again for final grades.'],
      ['No key yet', 'Quiz 2 has no answer key yet, so it has no scores. Add the key in the app.'],
      ['Not matched', '1 sheet on Quiz 1 is not matched to a student yet. Match it in the app.'],
      ['Not matched', '1 sheet on Quiz 2 is not matched to a student yet. Match it in the app.'],
      ['Left out', 'Quiz 3, Quiz 4: no sheets from this class yet.'],
      ['Left out', '1 quiz could not be read. They are still in the app.'],
    ]);
    expect(line(all, 'Out of'), ['Out of', '', '', '20', 'No key yet']);
  });

  test('several scores on one quiz, and different pass marks', () async {
    final cls = await db.addClassList('Grade 8');
    final ana = await student(db, cls, '004217', 'Ana Reyes');
    final ben = await student(db, cls, '004218', 'Ben Cruz');
    final q = await quiz(db, 'Quiz 1', cls, DateTime(2026, 9, 1), pass: 70);
    await sheet(db, q, cls, ana, 20, flagged: true);
    await sheet(db, q, cls, ben, 20, flagged: true);
    await sheet(db, await quiz(db, 'Quiz 2', cls, DateTime(2026, 9, 2), pass: 80), cls, ana, 20);
    final all = rows(await file());
    expect(all[5], ['To check', '2 scores on Quiz 1 are still to check. Check them in the app, then export again for final grades.']);
    expect(line(all, 'Pass mark').last, "Each quiz's");
  });

  test('tabNames', () {
    expect(tabNames(['Grade 8', 'grade 8', 'History', '[]:*?/\\', 'A' * 40]), ['Grade 8', 'grade 8 (2)', 'History (2)', 'Class', 'A' * 31]);
    expect(tabNames(['B' * 31, 'B' * 31]), ['B' * 31, '${'B' * 27} (2)']);
    expect(tabNames(['7/A', 'C', 'C', 'C']), ['7-A', 'C', 'C (2)', 'C (3)']);
    // Excel refuses a tab name that starts or ends with an apostrophe
    expect(tabNames(["'24 batch'"]), ['-24 batch-']);
    // never half of a surrogate pair
    expect(tabNames(['${'D' * 30}\u{1F600}']), ['D' * 30]);
  });

  test('file name', () {
    expect(gradebookFileName('7/A: "Narra"', _now), '7-A- -Narra- gradebook 2026-12-04.xlsx');
    expect(gradebookFileName(null, DateTime(2027, 1, 5)), 'All classes gradebook 2027-01-05.xlsx');
  });

  /// Two tabs, one of 14 quizzes (32 columns), and names Excel is fussy about.
  Future<String> wide(Directory dir) async {
    final cls = await db.addClassList('R&D <8> "north" of the very long river');
    final ana = await student(db, cls, '004217', 'Ana Reyes');
    for (var i = 1; i <= 14; i++) {
      await sheet(db, await quiz(db, 'Quiz $i & <more>', cls, DateTime(2026, 9, i)), cls, ana, 20);
    }
    await db.addClassList('[]:*?/\\');
    final path = '${dir.path}/g.xlsx';
    File(path).writeAsBytesSync(await file());
    return path;
  }

  test('opens in openpyxl', () async {
    final dir = Directory.systemTemp.createTempSync('gradebook');
    addTearDown(() => dir.deleteSync(recursive: true));
    // classes sort by name, and a name with no letter or digit comes first
    final seen = await openpyxl(await wide(dir), r'''
ws = wb.worksheets[1]
head = next(r for r in ws.iter_rows() if r[0].value == "Last name")
data = ws[head[0].row + 1]
print(json.dumps({"tabs": wb.sheetnames, "cols": ws.max_column, "frozen": ws.freeze_panes,
  "id": [data[2].value, data[2].data_type], "score": data[3].value, "last": [head[31].column_letter, data[31].value]}))
''');
    expect(jsonDecode(seen), {
      'tabs': ['Class', 'R&D <8> "north" of the very lon'],
      'cols': 33,
      'frozen': 'D12',
      'id': ['004217', 's'],
      'score': 20,
      'last': ['AF', 100],
    });
  }, skip: skipOpenpyxl);

  test('opens in LibreOffice', () async {
    final dir = Directory.systemTemp.createTempSync('gradebook');
    addTearDown(() => dir.deleteSync(recursive: true));
    final out = await Process.run(_soffice!, ['--headless', '--convert-to', 'csv', '--outdir', dir.path, await wide(dir)]);
    expect(out.exitCode, 0, reason: '${out.stderr}');
    expect(File('${dir.path}/g.csv').readAsStringSync(), contains('Last name'));
  }, skip: _soffice == null ? 'LibreOffice not found' : null);

  test('a typed score stays a number, and each tab lists the typed cells under the table', () async {
    final cls = await db.addClassList('Grade 8');
    final ana = await student(db, cls, '004217', 'Cruz, Ana');
    final ben = await student(db, cls, '004218', 'Reyes, Ben');
    final q = await quiz(db, 'Quiz 3', cls, DateTime(2026, 11, 4));
    await sheet(db, q, cls, ben, 15);
    await db.addTypedSheet(quizId: q, classListId: cls, studentRowId: ana, score: 18);
    final bytes = await file();
    final all = rows(bytes);
    final i = all.indexWhere((r) => r.isNotEmpty && r.first == 'Cruz');
    expect(all[i].sublist(0, 4), ['Cruz', 'Ana', '004217', '18']);
    final at = 'D${i + 1}'; // the first quiz column of Cruz's row
    expect(cell(bytes, at), allOf(isNot(contains('t="s"')), isNot(contains('inlineStr')), contains('<v>18</v>')));
    expect(all.last, ['\u270E Typed: Cruz, Ana (Quiz 3)']);
    expect(all.expand((r) => r).where((c) => c.contains('Typed')).length, 1); // none for Reyes's scan
  });

  test('the locked folder workbook keeps its first-row note and also lists the typed cells below the table', () async {
    final cls = await db.addClassList('Grade 8');
    final ana = await student(db, cls, '004217', 'Cruz, Ana');
    final q = await quiz(db, 'Quiz 3', cls, DateTime(2026, 11, 4));
    await db.addTypedSheet(quizId: q, classListId: cls, studentRowId: ana, score: 18);
    final bytes = Uint8List.fromList(await gradebookXlsx(await gradebooks(db), now: _now, locked: true));
    final all = rows(bytes);
    expect(all.first, ['Made by BubbleLibre. To change a score, change it in the app; this file is rewritten each time.']);
    expect(all.last, ['\u270E Typed: Cruz, Ana (Quiz 3)']);
  });
}
