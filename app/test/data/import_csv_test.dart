import 'package:bubblelibre/data/import_csv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Peña survives from a UTF-8 file and from an Excel latin1 file', () {
    expect(decodeCsvBytes([0x50, 0x65, 0xC3, 0xB1, 0x61]), 'Peña');
    expect(decodeCsvBytes([0x50, 0x65, 0xF1, 0x61]), 'Peña');
    final fromExcel = decodeCsvBytes([...'004217,Pe'.codeUnits, 0xF1, 0x61, 0x0D, 0x0A]);
    expect(parseClassListCsv(fromExcel).students.single.name, 'Peña');
  });

  test('4217 and 004217 in one file are the same student; the first row is kept, as typed', () {
    final r = parseClassListCsv('004217,Ana\n4217,Ana Again\n');
    expect(r.students.single.studentId, '004217');
    expect(r.problems.duplicates, ['4217']);
  });

  test('a UTF-8 BOM is still handled after decoding', () {
    final text = decodeCsvBytes([0xEF, 0xBB, 0xBF, ...'004217,Ana\n'.codeUnits]);
    expect(parseClassListCsv(text).students.single.studentId, '004217');
  });

  test('header skipped, Windows line endings, zeros kept, quoted comma, duplicate and blank reported', () {
    final r = parseClassListCsv('id,name\r\n'
        '004217,Ana Reyes\r\n'
        '\r\n'
        '004218,"Cruz, Ben"\r\n'
        '004217,Ana Again\r\n'
        '  004219 , Carla Santos \r\n');
    expect([for (final s in r.students) (s.studentId, s.name)], [
      ('004217', 'Ana Reyes'),
      ('004218', 'Cruz, Ben'),
      ('004219', 'Carla Santos'),
    ]);
    expect(r.problems.duplicates, ['004217']);
    expect(r.problems.emptyRows, [3]);
    expect(r.problems.badIds, isEmpty);
  });

  test('no header row: the first line is a student', () {
    final r = parseClassListCsv('004217,Ana\n004218,Ben\n');
    expect(r.students.map((s) => s.studentId), ['004217', '004218']);
    expect(r.problems.isEmpty, isTrue);
  });

  test('a row without an ID or with letters in it is reported, not dropped silently', () {
    final r = parseClassListCsv('Student ID,Name\n,Nameless\nA12,Letters\n004220,Dan\n');
    expect(r.students.single.studentId, '004220');
    expect(r.problems.emptyRows, [2]);
    expect(r.problems.badIds, [3]);
  });

  test('a byte order mark does not hide the header', () {
    final r = parseClassListCsv('﻿id,name\n004217,Ana\n');
    expect(r.students.single.name, 'Ana');
  });

  test('a spreadsheet saved with semicolons reads the same', () {
    final r = parseClassListCsv('id;name\n004217;Reyes, Ana\n');
    expect([for (final s in r.students) (s.studentId, s.name)], [('004217', 'Reyes, Ana')]);
  });

  test('a row with an ID but no name is reported, not imported (Add student needs a name too)', () {
    final r = parseClassListCsv('004217,\n004218,  \n004219\n004220,Dan\n');
    expect(r.students.single.studentId, '004220');
    expect(r.problems.noNames, [1, 2, 3]);
    expect(r.problems.isEmpty, isFalse);
  });

  group('the ID guess and the heading row (review findings 6 and 9)', () {
    ColumnGuess guess(List<List<String>> rows) => guessColumns(rows, findHeadingRow(rows));

    test('LRN beats a No. column that counts rows', () {
      final rows = [
        ['No.', 'LRN', 'Name'],
        ['1', '123456789012', 'Cruz, Ben'],
        ['2', '123456789013', 'Reyes, Ana'],
        ['10', '123456789014', 'Santos, Carla'],
      ];
      final g = guess(rows);
      expect((g.idCol, g.nameCol), (1, 2));
      expect(parseClassList(rows, g, removedIdKeys: const {}).students.map((s) => s.studentId), ['123456789012', '123456789013', '123456789014']);
    });

    test('ID, with No. first, still finds the ID heading', () {
      final g = guess([
        ['No.', 'Student ID', 'Name'],
        ['1', '260107', 'Cruz'],
        ['2', '260112', 'Reyes'],
      ]);
      expect(g.idCol, 1);
    });

    test('No., Num or Number is used only when there is no ID or LRN, and a column that is not a count wins', () {
      final g = guess([
        ['No.', 'Student number', 'Name'],
        ['1', '260107', 'Cruz'],
        ['2', '260112', 'Reyes'],
        ['3', '260104', 'Tan'],
      ]);
      expect((g.idCol, g.nameCol), (1, 2));
    });

    test('a lone running count is the ID when nothing else could be', () {
      final g = guess([
        ['No.', 'Name'],
        ['1', 'Cruz'],
        ['2', 'Reyes'],
      ]);
      expect((g.idCol, g.nameCol), (0, 1));
    });

    test('with no ID heading at all, the digits column that is not a count is the ID', () {
      final g = guess([
        ['Roll', 'Code', 'Name'],
        ['1', '260107', 'Cruz'],
        ['2', '260112', 'Reyes'],
      ]);
      expect(g.idCol, 1);
    });

    test('a title row of two words above the headings is not the heading row', () {
      final rows = [
        ['Teacher', 'Ms Reyes'],
        ['Student ID', 'Name'],
        ['123456', 'Juan'],
      ];
      expect(findHeadingRow(rows), 1);
      final g = guess(rows);
      expect((g.idCol, g.nameCol, parseClassList(rows, g, removedIdKeys: const {}).students.length), (0, 1, 1));
    });

    test('a first-row heading and a heading with only text rows below it are found as before', () {
      expect(findHeadingRow([['Student ID', 'Name'], ['1', 'A']]), 0);
      expect(findHeadingRow([['Student ID', 'Name'], ['Ana', 'Reyes']]), 0);
      expect(findHeadingRow([['004217', 'Ana']]), -1);
    });

    test('duplicates come with their row numbers', () {
      final r = parseClassList([['id', 'name'], ['1', 'A'], ['2', 'B'], ['001', 'C']], const ColumnGuess(idCol: 0, nameCol: 1, startRow: 1), removedIdKeys: const {});
      expect(r.problems.duplicateRows, {4: '001'});
    });
  });

  group('the heading row survives odd rows above and under it (review of fa7a0e1)', () {
    test('a title row with a number: School ID | 300123', () {
      final rows = [
        ['School ID', '300123'],
        ['No.', 'LRN', 'Name'],
        ['1', '123456789012', 'Cruz, Ben'],
        ['2', '123456789013', 'Reyes, Ana'],
      ];
      expect(findHeadingRow(rows), 1);
      final g = guessColumns(rows, 1);
      expect((g.idCol, g.nameCol, parseClassList(rows, g, removedIdKeys: const {}).students.length), (1, 2, 2));
    });

    test('a year above the headings', () {
      expect(findHeadingRow([['2026'], ['ID', 'Name'], ['1', 'A'], ['2', 'B']]), 1);
    });

    test('a first student with no ID is a row left out, not the headings', () {
      final rows = [
        ['ID', 'Last', 'First'],
        ['', 'Reyes', 'Ana'],
        ['1002', 'Cruz', 'Ben'],
        ['1003', 'Lim', 'Cy'],
      ];
      expect(findHeadingRow(rows), 0);
      final r = parseClassList(rows, guessColumns(rows, 0), removedIdKeys: const {});
      expect(r.students.map((s) => s.name), ['Cruz, Ben', 'Lim, Cy']);
      expect(r.problems.emptyRows, [2]);
    });

    test('headings with no known word are the last row of words above the first student', () {
      expect(findHeadingRow([['Teacher', 'Ms Reyes'], ['Apellido', 'Nombre', 'Codigo'], ['Cruz', 'Ben', '123456']]), 1);
    });
  });

  group('heading search keeps every row (final check of 17414ee)', () {
    List<List<String>> t(List<String> lines) => [for (final l in lines) [for (final c in l.split('|')) c == '-' ? '' : c]];
    // label, rows, heading row
    final cases = <(String, List<List<String>>, int)>[
      ('school name title', t(['School Name|Rizal High', 'ID|Name', '1001|Ana', '1002|Ben']), 1),
      ('no. lrn title', t(['School Name|Rizal High', 'No.|LRN|Name', '1|123456789012|Ana', '2|123456789013|Ben']), 1),
      ('teacher name title', t(['Teacher Name|Ms Reyes', 'ID|Name', '1001|Ana', '1002|Ben']), 1),
      ('first quarter title', t(['First Quarter|Math', 'ID|Name', '1001|Ana', '1002|Ben']), 1),
      ('unknown headings, No ID row', t(['Bilang|Pangalan', '1001|Ana', 'No ID|Ben', '1003|Cy']), 0),
      ('no headings, No ID row', t(['1001|Ana', 'No ID|Ben', '1003|Cy']), -1),
      ('first student has no ID, unknown headings', t(['Apelyido|Pangalan|Bilang', 'Reyes|Ana|-', 'Cruz|Ben|1002']), 0),
      ('first student has no ID, no headings', t(['-|Reyes|Ana', '1002|Cruz|Ben']), -1),
      ('student named No', t(['Apelyido|Pangalan|Bilang', 'No|Minho|-', 'Cruz|Ben|1002']), 0),
    ];
    for (final (label, rows, heading) in cases) {
      test('$label: heading row', () => expect(findHeadingRow(rows), heading));
      test('$label: students plus listed rows are all the data rows', () {
        final g = guessColumns(rows, findHeadingRow(rows));
        final r = parseClassList(rows, g, removedIdKeys: const {});
        final p = r.problems;
        final listed = p.emptyRows.length + p.badIds.length + p.noNames.length + p.duplicateRows.length + p.unreadable.length;
        expect(r.students.length + listed, rows.length - g.startRow);
      });
    }
    test('Ana and Cy are kept and Ben is listed', () {
      final rows = cases[4].$2;
      final r = parseClassList(rows, guessColumns(rows, findHeadingRow(rows)), removedIdKeys: const {});
      expect(r.students.map((s) => s.name), ['Ana', 'Cy']);
      expect(r.problems.badIds, [3]);
    });
    test('a first student with no ID under unknown headings is listed', () {
      final rows = cases[6].$2;
      final r = parseClassList(rows, guessColumns(rows, findHeadingRow(rows)), removedIdKeys: const {});
      expect(r.problems.emptyRows, [2]);
    });
  });
}
