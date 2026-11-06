import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:bubblelibre/app_state.dart';
import 'package:bubblelibre/data/backup_xlsx.dart';
import 'package:bubblelibre/data/db.dart';
import 'package:bubblelibre/data/quiz_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// A worksheet's rows, as the text of each cell.
List<List<String>> _rows(String xlsx, String sheet) {
  final xml = utf8.decode(_parts(xlsx)['xl/worksheets/sheet${_sheetNames.indexOf(sheet) + 1}.xml']!);
  String plain(String s) => s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&');
  return [
    for (final row in RegExp(r'<row\b.*?</row>', dotAll: true).allMatches(xml))
      [
        for (final c in RegExp(r'<(?:t xml:space="preserve"|v)>(.*?)</(?:t|v)>', dotAll: true).allMatches(row[0]!)) plain(c[1]!),
      ],
  ];
}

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
      expect(_rows(xlsx, 'Students').skip(1).map((r) => r.last), containsAll(['004217', '000018']));
      final students = utf8.decode(_parts(xlsx)['xl/worksheets/sheet3.xml']!);
      expect(students, contains('<is><t xml:space="preserve">000018</t></is>'));
    });

    test('text is escaped in the XML itself, which the unescaping reader above would hide', () {
      final classes = utf8.decode(_parts(xlsx)['xl/worksheets/sheet2.xml']!);
      expect(classes, contains('<t xml:space="preserve">Grade 8 Ñiño &amp; &lt;Co&gt;</t>'));
    });

    test('a name starting with = is the exact text cell, not a formula', () {
      final students = utf8.decode(_parts(xlsx)['xl/worksheets/sheet3.xml']!);
      expect(students, contains('<c r="B2" t="inlineStr"><is><t xml:space="preserve">=HYPERLINK("http://x","Ben")</t></is></c>'));
      for (final part in _parts(xlsx).entries.where((p) => p.key.startsWith('xl/worksheets/'))) {
        expect(utf8.decode(part.value), isNot(contains('<f>')), reason: part.key);
      }
      expect(_rows(xlsx, 'Students').any((r) => r.contains('=HYPERLINK("http://x","Ben")')), isTrue);
    });

    test('Scores has one row per student per quiz, with the scores the app shows', () {
      expect(_rows(xlsx, 'Scores'), [
        ['Class', 'Student', 'ID', 'Quiz', 'Date', 'Score', 'Max', 'Percent', 'Result'],
        // By name: = sorts before A.
        ['Grade 8 Ñiño & <Co>', '=HYPERLINK("http://x","Ben")', '000018', 'Math Quiz 3', '2026-09-19', 'Missed'],
        ['Grade 8 Ñiño & <Co>', 'Ana Reyes', '004217', 'Math Quiz 3', '2026-09-19', '7', '10', '70', 'Passed'],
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
      final scores = _rows(file, 'Scores').skip(1).map((r) => r.sublist(1, 5).join('|')).toList();
      expect(scores, contains('Ana Reyes|004217|Math Quiz 3|2026-09-19'));
      expect(scores.where((r) => r.startsWith('Ana Reyes')), hasLength(1)); // not the quiz she has no sheet for
      expect(scores.where((r) => r.startsWith('Zed Gone')), isEmpty);
      expect(_rows(file, 'Students').expand((r) => r), isNot(contains('Ana Reyes')));
      expect(_rows(file, 'Classes')[1].sublist(0, 3), ['Grade 8 Ñiño & <Co>', '1', '2']); // Ben only
    });

    test('a percent just under the pass mark is not rounded up to it, as on the report', () async {
      final db = AppDb.open(source);
      await db.setPassPercent(quiz, 71);
      final file = '${tmp.path}/under.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      expect(_rows(file, 'Scores')[2].sublist(7), ['70', 'Below pass']);
    });

    test('Read me starts with the warning to keep the file as it is', () {
      expect(_rows(xlsx, 'Read me').first, [
        'Keep this file as it is. Saving it in Excel can remove the backup inside. To edit numbers, use Save As to make a copy.',
      ]);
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
      await db.addQuiz(id: 99, name: 'Broken quiz', templateJson: '{not json');
      await db.setQuizClasses(99, [cls]);
      await db.addSheet(
          quizId: quiz, classListId: cls, studentRowId: ana, responsesJson: '{}', flagsJson: '[]', resolvedJson: '{not json', photo: _photo);
      final file = '${tmp.path}/bad.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final parts = _parts(file);
      expect(utf8.decode(parts[backupPart]!.sublist(0, 15)), 'SQLite format 3');
      expect(_rows(file, 'Quizzes').map((r) => r.first), ['Quiz', 'Math Quiz 3']);
      expect(_rows(file, 'Read me').expand((r) => r).join(' '),
          contains('2 rows could not be shown here. They are still in the backup.'));
    });

    test('characters XML cannot hold are left out of the sheet, not fatal to the backup', () async {
      final db = AppDb.open(source);
      final cls = await db.addClassList('Bad\u0007name\u{1F600}');
      await db.addStudent(classListId: cls, studentId: '1', name: 'x');
      final file = '${tmp.path}/odd.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      expect(_rows(file, 'Classes').any((r) => r.first == 'Badname\u{1F600}'), isTrue);
    });

    test('a cell is cut at 32,767 characters, never inside a surrogate pair', () async {
      final db = AppDb.open(source);
      await db.addClassList('${'a' * 32766}\u{1F600}tail');
      await db.addClassList('b' * 40000);
      final file = '${tmp.path}/long.xlsx';
      await writeBackupXlsx(db, file);
      await db.close();
      final names = _rows(file, 'Classes').skip(1).map((r) => r.first).toList();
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
    "missed": [c.value for c in wb["Scores"][2]],
    "score": [c.value for c in wb["Scores"][3]],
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
      expect(seen['missed'].sublist(5), [null, null, null, 'Missed']); // empty cells keep the columns in line
      expect(seen['score'], ['Grade 8 Ñiño & <Co>', 'Ana Reyes', '004217', 'Math Quiz 3', '2026-09-19', 7, 10, 70, 'Passed']);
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
                ? utf8.encode(utf8.decode(bytes).replaceAll('<v>7</v>', '<v>10</v>').replaceAll('Ana Reyes', 'Edited Name'))
                : bytes));
      });
      File(edited).writeAsBytesSync(ZipEncoder().encode(archive));
      expect(_rows(edited, 'Scores')[2].sublist(1, 6), ['Edited Name', '004217', 'Math Quiz 3', '2026-09-19', '10']);

      final db = await restored(edited);
      final cls = (await db.allClassLists()).single.id;
      expect((await db.studentsIn(cls)).map((s) => s.name), contains('Ana Reyes'));
      final file = '${tmp.path}/again.xlsx';
      await writeBackupXlsx(db, file);
      expect(_rows(file, 'Scores')[2], containsAllInOrder(['Ana Reyes', '004217', '7', '10', '70', 'Passed']));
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
    await recoverDbFiles(File('${tmp.path}/none.sqlite'), cache);
    expect(left.existsSync(), isFalse);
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
