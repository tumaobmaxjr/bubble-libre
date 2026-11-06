import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bubblelibre/data/db.dart' show studentIdKey;
import 'package:bubblelibre/data/import_csv.dart';
import 'package:bubblelibre/data/read_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

import 'xlsx_fixture.dart';

Uint8List _oneCell(String cellXml) => fakeXlsx([('S', sheet(['<row r="1">$cellXml</row>']), hidden: false)]);

String _cell(String cellXml) => readXlsx(_oneCell(cellXml)).values.single.single.single;

void main() {
  group('reading a workbook', () {
    test('reads_shared_and_inline_strings', () {
      final bytes = fakeXlsx([
        (
          'S',
          sheet([
            '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="inlineStr"><is><t>inline</t></is></c></row>',
            '<row r="2"><c r="A2" t="s"><v>1</v></c></row>',
          ]),
          hidden: false
        ),
      ], sharedStrings: '<sst><si><t>shared</t></si><si><r><t>rich </t></r><r><t>text</t></r><rPh><t>ignored</t></rPh></si></sst>');
      expect(readXlsx(bytes), {
        'S': [
          ['shared', 'inline'],
          ['rich text'],
        ]
      });
    });

    test('skips_hidden_tabs_and_rows', () {
      final bytes = fakeXlsx([
        ('Shown', sheet(['<row r="1"><c r="A1" t="inlineStr"><is><t>a</t></is></c></row>', '<row r="2" hidden="1"><c r="A2" t="inlineStr"><is><t>b</t></is></c></row>']), hidden: false),
        ('Secret', sheet(['<row r="1"><c r="A1" t="inlineStr"><is><t>c</t></is></c></row>']), hidden: true),
      ]);
      expect(readXlsx(bytes), {
        'Shown': [
          ['a']
        ]
      });
    });

    test('cells land in their column and row, however sparse the XML', () {
      final rows = readXlsx(fakeXlsx([
        ('S', sheet(['<row r="2"><c r="C2" t="inlineStr"><is><t>x</t></is></c></row>']), hidden: false)
      ])).values.single;
      expect(rows, [[], ['', '', 'x']]);
    });

    test('formula_uses_cached_value', () {
      expect(_cell('<c r="A1" t="str"><f>B1&amp;C1</f><v>Ana</v></c>'), 'Ana');
      expect(_cell('<c r="A1"><f>1+1</f><v>2</v></c>'), '2');
      expect(readXlsx(_oneCell('<c r="A1"><f>NOW()</f></c>')).values.single, isEmpty);
    });

    test('number_ids_whole_digits', () {
      expect(_cell('<c r="A1"><v>104000000000</v></c>'), '104000000000');
      expect(_cell('<c r="A1"><v>260107.0</v></c>'), '260107');
      expect(_cell('<c r="A1"><v>1.04E+11</v></c>'), '104000000000');
      expect(_cell('<c r="A1"><v>2.60107E5</v></c>'), '260107');
      expect(_cell('<c r="A1"><v>12345678901234</v></c>'), '12345678901234');
    });

    test('id_with_fraction_is_a_problem', () {
      // kept as it is, so the parser reports it and no wrong ID is made
      expect(_cell('<c r="A1"><v>260107.5</v></c>'), '260107.5');
      expect(_cell('<c r="A1"><v>1.5E+0</v></c>'), '1.5E+0');
      expect(_cell('<c r="A1"><v>-12</v></c>'), '-12');
      expect(_cell('<c r="A1"><v>1E+999999999</v></c>'), '1E+999999999');
      final r = parseClassList([['260107.5', 'Ana']], const ColumnGuess(idCol: 0, nameCol: 1), removedIdKeys: {});
      expect(r.students, isEmpty);
      expect(r.problems.badIds, [1]);
    });

    test('a text cell is never turned into a number', () {
      expect(_cell('<c r="A1" t="inlineStr"><is><t>260107.0</t></is></c>'), '260107.0');
    });

    test('escaped characters in text are restored', () {
      expect(_cell('<c r="A1" t="inlineStr"><is><t>a_x005F_x0041_b_x0041_</t></is></c>'), 'a_x0041_bA');
    });

    test('target paths with a leading slash resolve', () {
      final bytes = fakeXlsx(
        [('S', sheet(['<row r="1"><c r="A1" t="inlineStr"><is><t>a</t></is></c></row>']), hidden: false)],
        workbookRels: '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="x/worksheet" Target="/xl/worksheets/sheet1.xml"/></Relationships>',
      );
      expect(readXlsx(bytes)['S'], [
        ['a']
      ]);
    });
  });

  group('files that cannot be read', () {
    ImportFileProblem problem(Uint8List bytes, {int? maxBytes}) {
      try {
        readXlsx(bytes, maxBytes: maxBytes ?? 50 * 1024 * 1024);
      } on ImportFileProblem catch (e) {
        return e;
      }
      fail('no problem thrown');
    }

    final ole = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

    test('old_xls_message', () {
      expect(problem(Uint8List.fromList([...ole, ...List.filled(600, 0)])).message, contains('.xls'));
    });

    test('password_protected_message', () {
      final bytes = Uint8List.fromList([...ole, ...List.filled(100, 0), ...'EncryptedPackage'.codeUnits.expand((c) => [c, 0])]);
      expect(problem(bytes).message, contains('password'));
    });

    test('oversize_refused', () {
      final bytes = simpleXlsx([
        ['a'],
      ]);
      expect(problem(bytes, maxBytes: 10).message, contains('too big'));
    });

    test('damaged_file_message', () {
      expect(problem(Uint8List.fromList(utf8.encode('not a zip at all'))).message, contains("can't be read"));
      final good = simpleXlsx([
        ['a'],
      ]);
      expect(problem(Uint8List.sublistView(good, 0, good.length ~/ 2)).message, contains("can't be read"));
      // a workbook whose sheet is not XML
      final bad = fakeXlsx([('S', 'not xml <<', hidden: false)]);
      expect(problem(bad).message, contains("can't be read"));
    });

    test('a zip that is not a workbook is damaged, not empty', () {
      final a = Archive()..addFile(ArchiveFile.bytes('x.txt', [1, 2, 3]));
      expect(problem(Uint8List.fromList(ZipEncoder().encodeBytes(a))).message, contains("can't be read"));
    });
  });

  group('finding the table', () {
    test('title_rows_above_headings_found', () {
      final List<List<String>> rows = [
        ['Section Malunggay'],
        [],
        ['ID No.', 'Surname', 'Given name'],
        ['260107', 'Cruz', 'Ben'],
      ];
      expect(findHeadingRow(rows), 2);
      final cols = guessColumns(rows, 2);
      final r = parseClassList(rows, cols, removedIdKeys: {});
      expect(r.students.single.name, 'Cruz, Ben');
      expect(r.problems.isEmpty, isTrue);
    });

    test('no heading row: the first row is a student', () {
      final List<List<String>> rows = [
        ['004217', 'Ana'],
        ['004218', 'Ben'],
      ];
      expect(findHeadingRow(rows), -1);
      expect(parseClassList(rows, guessColumns(rows, -1), removedIdKeys: {}).students, hasLength(2));
    });

    test('surname_given_name_guessed', () {
      for (final h in [
        ['ID No.', 'Surname', 'Given name'],
        ['LRN', 'Last Name', 'First Name'],
        ['Student ID', 'Family name', 'Forename'],
      ]) {
        final c = guessColumns([h, ['1', 'a', 'b']], 0);
        expect((c.idCol, c.lastCol, c.firstCol, c.nameCol), (0, 1, 2, null), reason: '$h');
      }
    });

    test('name_column_guessed', () {
      final c = guessColumns([['Student No.', 'Full Name'], ['1', 'Ana Reyes']], 0);
      expect((c.idCol, c.nameCol, c.lastCol, c.firstCol), (0, 1, null, null));
    });

    test('any_column_order', () {
      final List<List<String>> rows = [
        ['Grade', 'Name', 'Remarks', 'ID'],
        ['8', 'Ana Reyes', '', '260107'],
      ];
      final c = guessColumns(rows, 0);
      expect((c.idCol, c.nameCol), (3, 1));
      expect(parseClassList(rows, c, removedIdKeys: {}).students.single.studentId, '260107');
    });

    test('columns guessed from contents when there are no headings', () {
      final List<List<String>> rows = [
        ['Ana Reyes', '260107'],
        ['Ben Cruz', '260108'],
      ];
      final c = guessColumns(rows, -1);
      expect((c.idCol, c.nameCol), (1, 0));
    });

    test('spaces_trimmed', () {
      final List<List<String>> rows = [
        ['ID', 'Last', 'First'],
        ['  260107 ', ' Cruz ', ' Ben  '],
        ['260108', '', ' Juan '],
      ];
      final r = parseClassList(rows, guessColumns(rows, 0), removedIdKeys: {});
      expect([for (final s in r.students) (s.studentId, s.name)], [('260107', 'Cruz, Ben'), ('260108', 'Juan')]);
    });

    test('ID lengths and returning students are reported', () {
      final List<List<String>> rows = [
        ['ID', 'Name'],
        ['4217', 'Ana'],
        ['004218', 'Ben'],
        ['0042190000', 'Cy'],
      ];
      final r = parseClassList(rows, guessColumns(rows, 0), removedIdKeys: {studentIdKey('4218')});
      expect(r.problems.mixedIdLengths, isTrue);
      expect(r.problems.longestId, 10);
      expect([for (final s in r.students) s.returning], [false, true, false]);
    });
  });

  test('template_reads_back_empty_with_headings', () {
    final tabs = readXlsx(templateXlsx());
    final rows = tabs.values.single;
    expect(rows, [
      ['Student ID', 'Last name', 'First name']
    ]);
    final r = parseClassList(rows, guessColumns(rows, findHeadingRow(rows)), removedIdKeys: {});
    expect(r.students, isEmpty);
    expect(r.problems.isEmpty, isTrue);
  });
}
