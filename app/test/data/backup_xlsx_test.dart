import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

const _sections = [{'type': 'options', 'options': 4, 'count': 10}];
const _sheetNames = ['Read me', 'Classes', 'Students', 'Quizzes', 'Scores'];
final _photo = Uint8List.fromList(List.generate(4096, (i) => i * 7 % 256));

/// BL_PYTHON, else python3, if it can import openpyxl: see the skip message.
final String? _openpyxl = () {
  final python = Platform.environment['BL_PYTHON'] ?? 'python3';
  try {
    return Process.runSync(python, ['-c', 'import openpyxl']).exitCode == 0 ? python : null;
  } on ProcessException {
    return null;
  }
}();

final String? _soffice = ['soffice', 'libreoffice'].where((c) {
  return Process.runSync('which', [c]).exitCode == 0;
}).firstOrNull;

Map<String, List<int>> _parts(String xlsx) => {
      for (final f in ZipDecoder().decodeBytes(File(xlsx).readAsBytesSync(), verify: true)) f.name: f.readBytes()!,
    };

/// A worksheet's rows, as the text of each cell; an empty cell is '' so columns keep their place.
List<List<String>> _rows(String xlsx, String sheet) {
  final xml = utf8.decode(_parts(xlsx)['xl/worksheets/sheet${_sheetNames.indexOf(sheet) + 1}.xml']!);
  String plain(String s) => s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&');
  return [
    for (final row in RegExp(r'<row\b.*?</row>', dotAll: true).allMatches(xml))
      () {
        final cells = <String>[];
        for (final c in RegExp(r'<c r="([A-Z])\d+"[^>]*>(?:<is><t xml:space="preserve">|<v>)(.*?)</(?:t|v)>', dotAll: true).allMatches(row[0]!)) {
          final at = c[1]!.codeUnitAt(0) - 65;
          while (cells.length <= at) {
            cells.add('');
          }
          cells[at] = plain(c[2]!);
        }
        return cells;
      }()
  ];
}

/// Rows below the title, School/Teacher/date lines and the gap: the heading row, then the data.
List<List<String>> _body(String xlsx, String sheet) => _rows(xlsx, sheet).skip(5).toList();

void main() {
  late Directory tmp;
  late File source;
  late String xlsx;
  late int quiz, ana;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('backup_xlsx');
    source = File('${tmp.path}/source.sqlite');
    xlsx = '${tmp.path}/backup.xlsx';
    final db = AppDb.open(source);
    final cls = await db.addClassList('Grade 8 Ñiño & <Co>');
    ana = await db.addStudent(classListId: cls, studentId: '004217', name: 'Ana Reyes');
    await db.addStudent(classListId: cls, studentId: '000018', name: '=HYPERLINK("http://x","Ben")');
    quiz = await createQuiz(db, {'name': 'Math Quiz 3', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections}, quizDate: DateTime(2026, 9, 19));
    await db.setKey(quiz, jsonEncode({'template_id': quiz, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
    await db.setPassPercent(quiz, 70);
    await db.setQuizClasses(quiz, [cls]);
    // 7 of 10 right, so 70%: Passed. Ben has no sheet.
    await db.addSheet(
      quizId: quiz,
      classListId: cls,
      studentRowId: ana,
      responsesJson: jsonEncode({'student_id': '004217', for (var q = 1; q <= 10; q++) 'q$q': q <= 7 ? 'A' : 'B'}),
      flagsJson: '[]',
      resolvedJson: '{}',
      photo: _photo,
    );
    await writeBackupXlsx(db, xlsx);
    await db.close();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('the workbook', () {
    test('holds the database as a package part, declared and related from the root', () {
      final parts = _parts(xlsx);
      expect(parts.keys, contains(backupPart));
      expect(utf8.decode(parts['[Content_Types].xml']!), contains('PartName="/$backupPart"'));
      expect(utf8.decode(parts['_rels/.rels']!), contains('Target="$backupPart"'));
      expect(utf8.decode(parts[backupPart]!.sublist(0, 15)), 'SQLite format 3');
    });

    test('leaves only the workbook behind', () {
      expect(tmp.listSync().map((e) => e.path.split('/').last), unorderedEquals(['source.sqlite', 'backup.xlsx']));
    });

    test('IDs keep leading zeros', () {
      expect(_body(xlsx, 'Students').skip(1).map((r) => r.last), containsAll(['004217', '000018']));
      final students = utf8.decode(_parts(xlsx)['xl/worksheets/sheet3.xml']!);
      expect(students, contains('<is><t xml:space="preserve">000018</t></is>'));
    });

    test('text is escaped in the XML itself, which the unescaping reader above would hide', () {
      final classes = utf8.decode(_parts(xlsx)['xl/worksheets/sheet2.xml']!);
      expect(classes, contains('<t xml:space="preserve">Grade 8 Ñiño &amp; &lt;Co&gt;</t>'));
    });

    test('a name starting with = is the exact text cell, not a formula', () {
      final students = utf8.decode(_parts(xlsx)['xl/worksheets/sheet3.xml']!);
      expect(students, contains('<t xml:space="preserve">=HYPERLINK("http://x","Ben")</t></is></c>'));
      for (final part in _parts(xlsx).entries.where((p) => p.key.startsWith('xl/worksheets/'))) {
        expect(utf8.decode(part.value), isNot(contains('<f>')), reason: part.key);
      }
      expect(_rows(xlsx, 'Students').any((r) => r.contains('=HYPERLINK("http://x","Ben")')), isTrue);
    });

    test('Scores has one row per student per quiz, with the scores the app shows', () {
      expect(_body(xlsx, 'Scores'), [
        ['Class', 'Last name', 'First name', 'Student ID', 'Quiz', 'Quiz date', 'Score', 'Out of', 'Percent', 'Result'],
        // By name: = sorts before A. Its comma splits it into last and first name.
        ['Grade 8 Ñiño & <Co>', '=HYPERLINK("http://x"', '"Ben")', '000018', 'Math Quiz 3', 'Sep 19, 2026', '', '10', '', 'Not scanned'],
        ['Grade 8 Ñiño & <Co>', 'Reyes', 'Ana', '004217', 'Math Quiz 3', 'Sep 19, 2026', '7', '10', '70', 'Passed'],
      ]);
    });

    test('a removed student keeps a Scores row for each quiz they have a sheet for, and is off the other tabs', () async {
      final db = AppDb.open(source);
      final other = await createQuiz(db, {'name': 'Math Quiz 4', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections});
      await db.setQuizClasses(other, [(await db.allClassLists()).single.id]);
      await db.removeStudent(ana);
      final gone = await db.addStudent(classListId: (await db.allClassLists()).single.id, studentId: '5', name: 'Zed Gone');
      await db.removeStudent(gone); // no sheet on either quiz
      final file = '${tmp.path}/removed.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final scores = _body(file, 'Scores').skip(1).map((r) => r.sublist(1, 6).join('|')).toList();
      expect(scores, contains('Reyes|Ana|004217|Math Quiz 3|Sep 19, 2026'));
      expect(_body(file, 'Scores').skip(1).map((r) => r.last), contains('Passed (Removed)'));
      expect(scores.where((r) => r.startsWith('Reyes|Ana')), hasLength(1)); // not the quiz she has no sheet for
      expect(scores.where((r) => r.startsWith('Gone|Zed')), isEmpty);
      expect(_rows(file, 'Students').expand((r) => r), isNot(contains('Ana Reyes')));
      expect(_body(file, 'Classes')[1].sublist(0, 3), ['Grade 8 Ñiño & <Co>', '1', '2']); // Ben only
    });

    test('a percent just under the pass mark is not rounded up to it, as on the report', () async {
      final db = AppDb.open(source);
      await db.setPassPercent(quiz, 71);
      final file = '${tmp.path}/under.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      expect(_body(file, 'Scores')[2].sublist(8), ['70', 'Below pass mark']);
    });

    test('Read me starts with the warning to keep the file as it is, and describes the layout', () {
      expect(_body(xlsx, 'Read me').first, [
        'Keep this file as it is. To restore your data later, use the file exactly as the app made it. To edit or print, save a copy first.',
      ]);
      final said = _rows(xlsx, 'Read me').expand((r) => r).join(' ');
      expect(said, contains('Last name'));
      expect(said, contains('Removed'));
    });

    test('the workbook asks Excel to open it read-only, ahead of its sheets', () {
      final xml = utf8.decode(_parts(xlsx)['xl/workbook.xml']!);
      expect(xml, contains('<fileSharing readOnlyRecommended="1"/>'));
      expect(xml.indexOf('<fileSharing'), lessThan(xml.indexOf('<sheets>')));
    });

    test('Read me says edits are not restored', () {
      final said = _rows(xlsx, 'Read me').expand((r) => r).join(' ');
      expect(said, contains("edits made in the spreadsheet aren't restored"));
      expect(said, contains('Restoring brings back what was saved'));
    });

    test('a quiz and a sheet that cannot be parsed are left out and counted, and the backup is still made', () async {
      final db = AppDb.open(source);
      final cls = (await db.allClassLists()).single.id;
      await db.addQuiz(id: 98, name: 'Broken, on no class', templateJson: '{not json');
      await db.addQuiz(id: 99, name: 'Broken quiz', templateJson: '{not json');
      await db.setQuizClasses(99, [cls]);
      await db.addSheet(
          quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{not json', photo: _photo);
      final file = '${tmp.path}/bad.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final parts = _parts(file);
      expect(utf8.decode(parts[backupPart]!.sublist(0, 15)), 'SQLite format 3');
      expect(_body(file, 'Quizzes').map((r) => r.first), ['Quiz', 'Math Quiz 3']);
      expect(_rows(file, 'Read me').expand((r) => r).join(' '),
          contains('3 rows could not be shown here. They are still in the backup.'));
    });

    test('a Missed student on a Done quiz scores 0, and one whose class is not Done reads Not scanned', () async {
      final db = AppDb.open(source);
      final cls = (await db.allClassLists()).single.id;
      final next = await createQuiz(db, {'name': 'Math Quiz 4', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections}, quizDate: DateTime(2026, 9, 20));
      await db.setKey(next, jsonEncode({'template_id': next, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
      await db.setQuizClasses(next, [cls]);
      await db.addSheet(quizId: next, classListId: cls, studentRowId: ana, flagsJson: '[]', resolvedJson: '{}',
          responsesJson: jsonEncode({'student_id': '004217', for (var q = 1; q <= 10; q++) 'q$q': 'A'}));
      final file = '${tmp.path}/missed.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final ben = [for (final r in _body(file, 'Scores')) if (r.length > 9 && r[3] == '000018') [r[4], ...r.sublist(6)]];
      expect(ben, [
        ['Math Quiz 3', '0', '10', '0', 'Missed'],
        ['Math Quiz 4', '', '10', '', 'Not scanned'],
      ]);
      final readMe = _rows(file, 'Read me').expand((r) => r).join(' ');
      expect(readMe, contains("Result is Passed, Below pass mark, Missed, Not scanned, To check, Excused or Exempt, using each quiz's own pass mark. "
          "Missed means no sheet once the class's quiz is Done: it counts as 0. Not scanned means no sheet yet. Not on the list yet means the student was added after the class took the quiz: "
          "it is in none of that quiz's numbers. A sheet with anything still to check"));
    });

    test('a late joiner reads Not on the list yet, grey, and the Read me says what it means', () async {
      final db = AppDb.open(source);
      final ben = (await db.allStudents()).firstWhere((s) => s.studentId == '000018').id;
      await (db.update(db.students)..where((s) => s.id.equals(ben))).write(StudentsCompanion(addedAt: Value(DateTime(2100))));
      final file = '${tmp.path}/late.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final row = _body(file, 'Scores').firstWhere((r) => r.length > 9 && r[3] == '000018' && r[4] == 'Math Quiz 3');
      expect(row.sublist(6), ['', '10', '', 'Not on the list yet']);
      expect(utf8.decode(_parts(file)['xl/worksheets/sheet${_sheetNames.indexOf('Scores') + 1}.xml']!), matches(RegExp(r's="1[01]" t="inlineStr"><is><t xml:space="preserve">Not on the list yet<')));
      expect(_rows(file, 'Read me').expand((r) => r).join(' '),
          contains("Not scanned means no sheet yet. Not on the list yet means the student was added after the class took the quiz: it is in none of that quiz's numbers."));
    });

    test('a quiz with a sheet that cannot be read makes no 0: that sheet may be the Missed student\'s', () async {
      final db = AppDb.open(source);
      final cls = (await db.allClassLists()).single.id;
      final ben = (await db.allStudents()).firstWhere((s) => s.studentId == '000018').id;
      await db.addSheet(quizId: quiz, classListId: cls, studentRowId: ben, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{not json');
      final next = await createQuiz(db, {'name': 'Math Quiz 4', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections}, quizDate: DateTime(2026, 9, 20));
      await db.setQuizClasses(next, [cls]);
      await db.addSheet(quizId: next, classListId: cls, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{}');
      final file = '${tmp.path}/unread.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final row = _body(file, 'Scores').firstWhere((r) => r.length > 9 && r[3] == '000018' && r[4] == 'Math Quiz 3');
      expect(row.sublist(6), ['', '10', '', 'Not scanned']);
    });

    test('characters XML cannot hold are left out of the sheet, not fatal to the backup', () async {
      final db = AppDb.open(source);
      final cls = await db.addClassList('Bad\u0007name\u{1F600}');
      await db.addStudent(classListId: cls, studentId: '1', name: 'x');
      final file = '${tmp.path}/odd.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      expect(_body(file, 'Classes').any((r) => r.first == 'Badname\u{1F600}'), isTrue);
    });

    test('a cell is cut at 32,767 characters, never inside a surrogate pair', () async {
      final db = AppDb.open(source);
      await db.addClassList('${'a' * 32766}\u{1F600}tail');
      await db.addClassList('b' * 40000);
      final file = '${tmp.path}/long.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final names = _body(file, 'Classes').skip(1).map((r) => r.first).toList();
      expect(names.map((n) => n.length), containsAll([32766, 32767]));
      expect(names.every((n) => !n.contains('\u{1F600}') && n.runes.every((r) => r < 0xD800 || r > 0xDFFF)), isTrue);
    });

    test('text that looks like an XML character code is kept literally', () async {
      final db = AppDb.open(source);
      await db.addClassList('Room _x0041_ & _x005F_');
      final file = '${tmp.path}/code.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final xml = utf8.decode(_parts(file)['xl/worksheets/sheet2.xml']!);
      expect(xml, contains('<t xml:space="preserve">Room _x005F_x0041_ &amp; _x005F_x005F_</t>'));
    });

    test('the file opens with Python openpyxl and has the five sheets', () async {
      final out = await Process.run(_openpyxl!, [
        '-c',
        r'''
import json, sys, openpyxl
wb = openpyxl.load_workbook(sys.argv[1])
from openpyxl.packaging.workbook import WorkbookPackage
import zipfile
from xml.etree import ElementTree as ET
raw = zipfile.ZipFile(sys.argv[1]).read("xl/workbook.xml")
tags = [c.tag.split("}")[1] for c in ET.fromstring(raw)]
order = list(WorkbookPackage.__elements__)
pkg = WorkbookPackage.from_tree(ET.fromstring(raw))
print(json.dumps({
    "order_ok": tags == sorted(tags, key=order.index),
    "read_only": pkg.fileSharing.readOnlyRecommended,
    "sheets": wb.sheetnames,
    "ids": [[c.value, c.data_type] for c in wb["Students"]["C"]],
    "names": [[c.value, c.data_type] for c in wb["Students"]["B"]],
    "missed": [c.value for c in wb["Scores"][7]],
    "score": [c.value for c in wb["Scores"][8]],
}))
''',
        xlsx,
      ], stdoutEncoding: utf8);
      expect(out.exitCode, 0, reason: '${out.stderr}');
      final seen = jsonDecode(out.stdout as String) as Map<String, dynamic>;
      expect(seen['sheets'], _sheetNames);
      expect(seen['order_ok'], isTrue); // children of <workbook> in the ECMA-376 order
      expect(seen['read_only'], isTrue);
      expect(seen['ids'], containsAll([['004217', 's'], ['000018', 's']]));
      expect(seen['names'], containsAll([['=HYPERLINK("http://x","Ben")', 's']]));
      expect(seen['missed'].sublist(6), [null, 10, null, 'Not scanned']); // empty cells keep the columns in line
      expect(seen['score'], ['Grade 8 Ñiño & <Co>', 'Reyes', 'Ana', '004217', 'Math Quiz 3', 'Sep 19, 2026', 7, 10, 70, 'Passed']);
    }, // In CI (CI=true) it must run, so a missing openpyxl fails there rather than skipping.
        skip: _openpyxl == null && Platform.environment['CI'] == null
            ? 'openpyxl not found: set BL_PYTHON to a Python that has it (python3 -m pip install openpyxl)'
            : false);

    test('LibreOffice headless converts it without error', () async {
      final out = await Process.run(_soffice!, ['--headless', '--convert-to', 'csv', '--outdir', tmp.path, xlsx]);
      expect(out.exitCode, 0, reason: '${out.stderr}');
      expect(File('${tmp.path}/backup.csv').existsSync(), isTrue);
    }, skip: _soffice == null ? 'LibreOffice not installed: the conversion was not checked' : false);
  });

  group('formal layout', () {
    final months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

    Future<String> written(Future<void> Function(AppDb db) change, {String? school, String? teacher, String name = 'formal'}) async {
      final db = AppDb.open(source);
      await change(db);
      final file = '${tmp.path}/$name.xlsx';
      await writeBackupXlsx(db, file, school: school, teacher: teacher);
      await db.close();
      return file;
    }

    String sheetXml(String file, String tab) => utf8.decode(_parts(file)['xl/worksheets/sheet${_sheetNames.indexOf(tab) + 1}.xml']!);

    test('each tab has title, school, teacher and date saved', () async {
      final file = await written((_) async {}, school: 'Rizal High', teacher: 'Ms. Cruz');
      final now = DateTime.now();
      for (final tab in _sheetNames) {
        final rows = _rows(file, tab);
        expect(rows[0].first, tab == 'Read me' ? 'BubbleLibre backup' : tab);
        expect(rows.sublist(1, 4), [
          ['School', 'Rizal High'],
          ['Teacher', 'Ms. Cruz'],
          ['Saved on', '${months[now.month - 1]} ${now.day}, ${now.year}'],
        ]); // one label and value to a line: a long name has empty cells to run into
      }
    });

    test('blank school and teacher are allowed', () {
      expect(_rows(xlsx, 'Scores').sublist(1, 3), [['School'], ['Teacher']]);
      expect(_body(xlsx, 'Scores'), isNotEmpty);
    });

    test('heading row frozen and styled', () {
      final scores = sheetXml(xlsx, 'Scores');
      expect(scores, contains('<pane ySplit="6" topLeftCell="A7" activePane="bottomLeft" state="frozen"/>'));
      expect(scores, contains('<c r="A6" s="1" t="inlineStr">'));
      expect(scores, isNot(contains('<c r="A7" s="1"')));
      expect(sheetXml(xlsx, 'Read me'), isNot(contains('<pane')));
      final styles = utf8.decode(_parts(xlsx)['xl/styles.xml']!);
      expect(styles, contains('FF1B1E21')); // the dark heading
      expect(styles, contains('<b/>'));
      expect(utf8.decode(_parts(xlsx)['[Content_Types].xml']!), contains('/xl/styles.xml'));
      expect(utf8.decode(_parts(xlsx)['xl/_rels/workbook.xml.rels']!), contains('styles.xml'));
    });

    test('white text only sits on a fill, so the School, Teacher and date labels can be read', () {
      final styles = utf8.decode(_parts(xlsx)['xl/styles.xml']!);
      final fonts = RegExp(r'<font>.*?</font>').allMatches(styles.substring(0, styles.indexOf('</fonts>'))).map((m) => m[0]!).toList();
      final xfs = styles.substring(styles.indexOf('<cellXfs'));
      for (final xf in RegExp(r'<xf [^>]*fontId="(\d+)" fillId="(\d+)"').allMatches(xfs)) {
        if (fonts[int.parse(xf[1]!)].contains('FFFFFFFF')) expect(xf[2], isNot('0'), reason: 'white text with no fill is invisible');
      }
      expect(sheetXml(xlsx, 'Scores'), contains('<c r="A2" s="4" t="inlineStr">')); // School
    });

    test('percent is a number shown with a % sign, and dates read like the board', () {
      expect(utf8.decode(_parts(xlsx)['xl/styles.xml']!), contains('formatCode="0&quot;%&quot;"'));
      expect(sheetXml(xlsx, 'Scores'), contains('<c r="I8" s="6"><v>70</v></c>')); // banded row
      expect(_body(xlsx, 'Quizzes')[1][1], 'Sep 19, 2026');
    });

    test('the board\'s look: bordered cells, right-aligned number heads, 22.5pt rows, 20pt title, red and grey words', () {
      final scores = sheetXml(xlsx, 'Scores');
      expect(scores, contains('<sheetFormatPr defaultRowHeight="22.5" customHeight="1"/>'));
      expect(scores, contains('<c r="G6" s="12" t="inlineStr">')); // Score
      expect(scores, contains('<c r="A6" s="1" t="inlineStr">')); // Class stays left
      expect(scores, contains('<c r="G7" s="7"/>')); // a blank Score on a plain row keeps its border
      final styles = utf8.decode(_parts(xlsx)['xl/styles.xml']!);
      for (final s in ['FFC9CCD0', '<sz val="20"/>', 'FFB3261E', 'FF5A5F65']) {
        expect(styles, contains(s));
      }
    });

    test('rows are lightly banded', () {
      final scores = sheetXml(xlsx, 'Scores');
      expect(scores, contains('<c r="A7" s="7" t="inlineStr">')); // first data row plain, bordered
      expect(scores, contains('<c r="A8" s="3" t="inlineStr">'));
    });

    test('column widths set', () {
      for (final tab in _sheetNames) {
        expect(sheetXml(xlsx, tab), matches(RegExp(r'<cols><col min="1" max="1" width="[\d.]+" customWidth="1"/>')));
      }
    });

    test('Last and First come from the name shown, last name first', () async {
      final file = await written((db) async {
        final cls = (await db.allClassLists()).single.id;
        await db.addStudent(classListId: cls, studentId: '7', name: 'Dela Cruz, Juan');
        await db.addStudent(classListId: cls, studentId: '8', name: 'Maria Dela Cruz');
      });
      final names = {for (final r in _body(file, 'Scores').skip(1)) r[3]: r.sublist(1, 3)};
      expect(names['7'], ['Dela Cruz', 'Juan']);
      expect(names['8'], ['Dela Cruz', 'Maria']);
    });

    test('result values use each quiz\'s own pass mark, and to-check or no-key rows show no score', () async {
      final file = await written((db) async {
        final cls = (await db.allClassLists()).single.id;
        Future<int> quizWith(String name, int pass, {bool key = true}) async {
          final q = await createQuiz(db, {'name': name, 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections});
          if (key) await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
          await db.setPassPercent(q, pass);
          await db.setQuizClasses(q, [cls]);
          return q;
        }

        String answers(int right) => jsonEncode({'student_id': '004217', for (var q = 1; q <= 10; q++) 'q$q': q <= right ? 'A' : 'B'});
        Future<void> sheet(int q, String responses, {String flags = '[]'}) =>
            db.addSheet(quizId: q, classListId: cls, studentRowId: ana, responsesJson: responses, flagsJson: flags, resolvedJson: '{}', photo: _photo);
        await sheet(await quizWith('Hard', 80), answers(7)); // 70 under 80
        await sheet(await quizWith('Unkeyed', 50, key: false), answers(7));
        await sheet(
            await quizWith('Flagged', 50),
            answers(7),
            flags: jsonEncode([{'question': 'q3', 'reason': 'two marks', 'cells': [[0, 0]], 'suggestion': null}]));
        await quizWith('Nobody', 50);
      }, name: 'results');
      final byQuiz = {
        for (final r in _body(file, 'Scores').skip(1)) if (r[1] == 'Reyes' && r[2] == 'Ana') r[4]: r.sublist(6),
      };
      expect(byQuiz['Math Quiz 3'], ['7', '10', '70', 'Passed']);
      expect(byQuiz['Hard'], ['7', '10', '70', 'Below pass mark']);
      expect(byQuiz['Unkeyed'], ['', '', '', 'To check']);
      expect(byQuiz['Flagged'], ['', '10', '', 'To check']);
      expect(_body(file, 'Scores').where((r) => r[4] == 'Nobody').map((r) => r.last), everyElement('Not scanned'));
    });

    test('a student on two lists gets a row per list, and an unmatched sheet its own row', () async {
      final file = await written((db) async {
        final other = await db.addClassList('Grade 9');
        await db.addStudent(classListId: other, studentId: '004217', name: 'Ana Reyes');
        await db.setQuizClasses(quiz, [(await db.allClassLists()).first.id, other]);
        await db.addSheet(
            quizId: quiz,
            classListId: other,
            studentRowId: null,
            responsesJson: jsonEncode({'student_id': '999999', for (var q = 1; q <= 10; q++) 'q$q': 'A'}),
            flagsJson: '[]',
            resolvedJson: '{}',
            photo: _photo);
      }, name: 'lists');
      final rows = _body(file, 'Scores').skip(1).toList();
      expect(rows.where((r) => r[1] == 'Reyes' && r[2] == 'Ana').map((r) => r[0]), unorderedEquals(['Grade 8 Ñiño & <Co>', 'Grade 9']));
      final unmatched = rows.singleWhere((r) => r[3] == '999999');
      expect(unmatched, ['Grade 9', '', '', '999999', 'Math Quiz 3', 'Sep 19, 2026', '', '10', '', 'To check']);
    });

    test('a quiz with no classes and no sheets has no rows', () async {
      final file = await written((db) async => createQuiz(db, {'name': 'Lonely', 'sections': _sections}), name: 'lonely');
      expect(_body(file, 'Scores').where((r) => r[4] == 'Lonely'), isEmpty);
    });

    test('restore reads the database part only: a backup with school and teacher restores the same', () async {
      final file = await written((_) async {}, school: 'Rizal High', teacher: 'Ms. Cruz', name: 'named');
      final extracted = '${tmp.path}/named.sqlite';
      expect(await extractBackupDb(file, extracted), isTrue);
      final db = AppDb.open(File(extracted));
      expect(await db.backupContents(extracted), (quizzes: 1, sheets: 1));
      await db.close();
    });
  });

  group('restore from a workbook', () {
    late File live;

    setUp(() async {
      live = File('${tmp.path}/live.sqlite');
      final db = AppDb.open(live);
      await createQuiz(db, {'name': 'On this phone', 'sections': _sections});
      await db.close();
    });

    ProviderContainer phone() {
      final container = ProviderContainer(overrides: [
        dbFileProvider.overrideWithValue(() async => live),
        dbProvider.overrideWith((ref) {
          final db = AppDb.open(live);
          ref.onDispose(() => db.close().catchError((Object _) {}));
          return db;
        }),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    /// The whole path a picked workbook takes: extract, check, swap.
    Future<AppDb> restored(String workbook) async {
      final container = phone();
      final extracted = '${tmp.path}/extracted.sqlite';
      expect(await isZipFile(workbook), isTrue);
      expect(await extractBackupDb(workbook, extracted), isTrue);
      expect(await container.read(dbProvider).backupContents(extracted), (quizzes: 1, sheets: 1));
      await container.read(restoreDbProvider)(extracted);
      return container.read(dbProvider);
    }

    test('backup then restore brings back quizzes, sheets and photos', () async {
      final db = await restored(xlsx);
      expect((await db.allQuizzes()).single.name, 'Math Quiz 3');
      final sheet = (await db.sheetsOfClass((await db.allClassLists()).single.id)).single;
      expect(sheet.studentRowId, ana);
      expect(await db.sheetPhoto(sheet.id), _photo);
      expect(await db.studentsIn((await db.allClassLists()).single.id), hasLength(2));
    });

    test('edits to the Scores sheet are ignored on restore', () async {
      final edited = '${tmp.path}/edited.xlsx';
      final archive = Archive();
      _parts(xlsx).forEach((name, bytes) {
        archive.add(ArchiveFile.bytes(
            name,
            name == 'xl/worksheets/sheet5.xml'
                ? utf8.encode(utf8.decode(bytes).replaceAll('<v>7</v>', '<v>10</v>').replaceAll('Reyes', 'Edited'))
                : bytes));
      });
      File(edited).writeAsBytesSync(ZipEncoder().encode(archive));
      expect(_body(edited, 'Scores')[2].sublist(1, 7), ['Edited', 'Ana', '004217', 'Math Quiz 3', 'Sep 19, 2026', '10']);

      final db = await restored(edited);
      final cls = (await db.allClassLists()).single.id;
      expect((await db.studentsIn(cls)).map((s) => s.name), contains('Ana Reyes'));
      final file = '${tmp.path}/again.xlsx';
      await writeBackupXlsx(db, file);
      expect(_body(file, 'Scores')[2], containsAllInOrder(['Reyes', 'Ana', '004217', '7', '10', '70', 'Passed']));
    });
  });

  group('extracting', () {
    late String out;
    setUp(() => out = '${tmp.path}/out.sqlite');

    test('an old .sqlite is not a zip, and neither is a short file', () async {
      expect(await isZipFile(source.path), isFalse);
      expect(await isZipFile((File('${tmp.path}/short')..writeAsBytesSync([0x50])).path), isFalse);
    });

    test('a workbook without the part says so', () async {
      final plain = File('${tmp.path}/plain.xlsx')
        ..writeAsBytesSync(ZipEncoder().encode(Archive()..add(ArchiveFile.string('xl/workbook.xml', '<workbook/>'))));
      expect(await extractBackupDb(plain.path, out), isFalse);
      expect(File(out).existsSync(), isFalse);
    });

    test('a truncated backup is damaged, not just "not a backup"', () async {
      final bytes = File(xlsx).readAsBytesSync();
      final cut = File('${tmp.path}/cut.xlsx')..writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
      await expectLater(extractBackupDb(cut.path, out), throwsA(isA<DamagedBackup>()));
    });

    test('a truncated zip that is no workbook is only a format error', () async {
      final big = ZipEncoder().encode(Archive()..add(ArchiveFile.string('notes.txt', 'hello ' * 500)));
      final cut = File('${tmp.path}/cut.zip')..writeAsBytesSync(big.sublist(0, big.length ~/ 2));
      await expectLater(extractBackupDb(cut.path, out), throwsA(allOf(isA<FormatException>(), isNot(isA<DamagedBackup>()))));
    });

    test('two entries named like the backup part are refused', () async {
      // The encoder keeps one entry per name, so the second is renamed in the bytes, same length.
      final other = '${backupPart.substring(0, backupPart.length - 1)}X';
      final bytes = ZipEncoder().encode(Archive()
        ..add(ArchiveFile.string(backupPart, 'first'))
        ..add(ArchiveFile.string(other, 'second')));
      final text = latin1.decode(bytes).replaceAll(other, backupPart);
      final two = File('${tmp.path}/two.xlsx')..writeAsBytesSync(latin1.encode(text));
      await expectLater(extractBackupDb(two.path, out), throwsA(isA<FormatException>()));
      expect(File(out).existsSync(), isFalse);
    });

    test('a part bigger than the free space is refused before anything is written', () async {
      await expectLater(extractBackupDb(xlsx, out, freeBytes: 1000), throwsA(isA<NotEnoughSpace>()));
      expect(File(out).existsSync(), isFalse);
      expect(await extractBackupDb(xlsx, out, freeBytes: 1 << 40), isTrue);
    });

    test('a part declared bigger than the cap is refused before anything is written', () async {
      await expectLater(extractBackupDb(xlsx, out, maxBytes: 1000), throwsA(isA<FormatException>()));
      expect(File(out).existsSync(), isFalse);
    });

    test('a flipped byte inside the database is caught by the checksum, even if sqlite would not notice', () async {
      // Stored, so the flip lands in the photo's bytes: quick_check does not read blobs' content.
      final zipped = '${tmp.path}/stored.xlsx';
      final archive = Archive();
      _parts(xlsx).forEach((name, bytes) {
        archive.add(ArchiveFile.noCompress(name, bytes.length, bytes));
      });
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      final at = _indexOf(bytes, _photo.sublist(100, 164));
      expect(at, greaterThan(0));
      bytes[at] ^= 0xFF;
      File(zipped).writeAsBytesSync(bytes);
      await expectLater(extractBackupDb(zipped, out), throwsA(isA<DamagedBackup>()));
    });
  });

  test('startup clears an extraction a killed restore left in the cache', () async {
    final cache = Directory('${tmp.path}/cache');
    final left = File('${cache.path}/restoring-backup/backup.sqlite')..createSync(recursive: true);
    final copy = File('${cache.path}/restoring-copy/BubbleLibre backup 2026-12-10.xlsx')..createSync(recursive: true);
    await recoverDbFiles(File('${tmp.path}/none.sqlite'), cache);
    expect(left.existsSync(), isFalse);
    expect(copy.existsSync(), isFalse);
  });

  test('Scores lists the typed results in a note under the table', () async {
    final tmp = Directory.systemTemp.createTempSync('backup_typed');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final db = AppDb.open(File('${tmp.path}/typed.sqlite'));
    final cls = await db.addClassList('C');
    final ben = await db.addStudent(classListId: cls, studentId: '000019', name: 'Cruz, Ben');
    final q = await createQuiz(db, {'name': 'Quiz 4', 'paper': 'a4', 'student_id_digits': 6, 'sections': _sections});
    await db.setKey(q, jsonEncode({'template_id': q, 'questions': {for (var i = 1; i <= 10; i++) 'q$i': {'answer': 'A'}}}));
    await db.setQuizClasses(q, [cls]);
    await db.addTypedSheet(quizId: q, classListId: cls, studentRowId: ben, score: 8);
    final out = '${tmp.path}/typed.xlsx';
    await writeBackupXlsx(db, out);
    await db.close();
    final rows = _body(out, 'Scores');
    expect(rows.last, ['\u270E Typed: Cruz, Ben (Quiz 4)']);
    expect(rows.firstWhere((r) => r.length > 9 && r[3] == '000019')[6], '8'); // still a number
  });
}

int _indexOf(List<int> haystack, List<int> needle) {
  outer:
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}
