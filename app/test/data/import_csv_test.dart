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
}
