import 'dart:convert';

import 'package:csv/csv.dart';

import 'db.dart' show studentIdKey;

/// UTF-8 if the file is valid UTF-8, else latin1: Excel's plain "CSV" is windows-1252, the same for ñ and accents.
String decodeCsvBytes(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

class ImportedStudent {
  const ImportedStudent(this.studentId, this.name, {this.returning = false, this.existing = false});
  final String studentId; // text: "004217" stays "004217"
  final String name;
  final bool returning; // a removed student of the class, who comes back with their scores
  final bool existing; // already on the class: left as they are, not added again
}

/// Rows not imported, so nothing is dropped without the teacher seeing it. Row numbers count
/// from 1, as a spreadsheet shows them.
class ImportProblems {
  final duplicates = <String>[]; // IDs seen before; the first row with the ID is kept
  final duplicateRows = <int, String>{}; // the same, by row number: row to its ID
  final emptyRows = <int>[]; // rows with no ID
  final badIds = <int>[]; // rows whose ID is not all digits
  final noNames = <int>[]; // rows with an ID but no name
  final unreadable = <int, String>{}; // rows whose ID cell can't be trusted (too long for a number, or a date), with why
  var mixedIdLengths = false; // imported IDs of different lengths: Excel may have dropped leading zeros
  var longestId = 0; // digits in the longest imported ID

  bool get isEmpty => duplicates.isEmpty && emptyRows.isEmpty && badIds.isEmpty && noNames.isEmpty && unreadable.isEmpty;
}

/// The reader's stand-in for a row left out as hidden: it keeps the real row numbers of the rows after it.
const hiddenRowMark = '\u0000hidden';

/// The reader's stand-ins for a number cell it will not turn into an ID.
const idTooLongMark = '\u0000long', idIsDateMark = '\u0000date';

bool isHiddenRow(List<String> row) => row.length == 1 && row[0] == hiddenRowMark;

const _unreadableWhy = {
  idTooLongMark: 'ID too long to read: store it as text in Excel',
  idIsDateMark: 'ID is a date, not a number: store it as text in Excel',
};

typedef ParsedList = ({List<ImportedStudent> students, ImportProblems problems});

/// Which columns hold what; null for none. A name is [nameCol], or [lastCol] and [firstCol]. Students start at [startRow].
class ColumnGuess {
  const ColumnGuess({this.idCol, this.nameCol, this.lastCol, this.firstCol, this.startRow = 0});
  final int? idCol, nameCol, lastCol, firstCol;
  final int startRow;
}

final _digits = RegExp(r'^\d+$');

/// The text of a CSV file as rows. A trailing newline decodes as one last empty row; it is not a row the teacher wrote.
List<List<String>> csvRows(String text) {
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final rows = [
    for (final r in Csv(skipEmptyLines: false).decode(text)) [for (final f in r) '$f'],
  ];
  while (rows.isNotEmpty && rows.last.every((f) => f.trim().isEmpty)) {
    rows.removeLast();
  }
  return rows;
}

String _at(List<String> row, int? col) => col == null || col >= row.length ? '' : row[col].trim();

/// The row of column headings above the students, or -1 when the list has none. Title rows above it are skipped.
int findHeadingRow(List<List<String>> rows) {
  bool isDigits(String c) => _digits.hasMatch(c.trim());
  bool hasIdBelow(int i) => rows.skip(i + 1).any((r) => r.any(isDigits));
  // a heading row has words, no digit anywhere, and (unless it is the first row) a student row below it
  final candidates = [
    for (var i = 0; i < rows.length && i < 30; i++)
      if (_wordsOnly(rows[i]) && (i == 0 || hasIdBelow(i))) i,
  ];
  // the row that names the columns: most of its cells hold a heading word, so "School Name | Rizal High" and "No ID | Ben" are not it
  bool named(int i) {
    final cells = rows[i].where((c) => c.trim().isNotEmpty);
    return cells.where((c) => _headingWords.any(_wordsOf(c).contains)).length * 2 > cells.length;
  }
  final headed = candidates.where(named).firstOrNull;
  if (headed != null) return headed;
  // else the last row of words above the first student that has a cell over one of the student's digit columns
  final student = rows.indexWhere((r) => r.any(isDigits) && r.any((c) => c.contains(RegExp(r'[^\d\s]'))));
  if (student < 0) return candidates.firstOrNull ?? -1;
  bool over(int i) => [for (final (c, v) in rows[student].indexed) if (isDigits(v)) c].any((c) => c < rows[i].length && rows[i][c].trim().isNotEmpty);
  return candidates.where((i) => i < student && over(i)).lastOrNull ?? -1;
}

bool _wordsOnly(List<String> row) {
  final cells = row.where((c) => c.trim().isNotEmpty);
  return cells.length >= 2 && !cells.any((c) => c.contains(RegExp(r'\d')));
}

Set<String> _wordsOf(String heading) => heading.toLowerCase().split(RegExp(r'[^a-z]+')).toSet();

/// Words that name a column in a class list heading.
const _headingWords = ['id', 'lrn', 'no', 'num', 'number', 'name', 'last', 'first', 'surname', 'given', 'family', 'forename', 'student', 'learner', 'pupil'];

/// Guesses the columns from the headings, then from what the cells hold.
ColumnGuess guessColumns(List<List<String>> rows, int headingRow) {
  final start = headingRow + 1;
  final heads = headingRow < 0 ? const <String>[] : rows[headingRow];
  List<int> findAll(bool Function(Set<String> words) test, {int? not}) =>
      [for (final (i, h) in heads.indexed) if (i != not && test(h.toLowerCase().split(RegExp(r'[^a-z]+')).toSet())) i];
  int? find(bool Function(Set<String> words) test, {int? not}) => findAll(test, not: not).firstOrNull;

  final shown = rows.skip(start).where((r) => !isHiddenRow(r)).take(50).toList();
  final width = shown.fold(heads.length, (m, r) => r.length > m ? r.length : m);
  List<String> cellsOf(int c) => [for (final r in shown) _at(r, c)].where((c) => c.isNotEmpty).toList();
  bool all(int c, bool Function(String) test) {
    final cells = cellsOf(c);
    return cells.isNotEmpty && cells.every(test);
  }

  // an ID column is digits in most shown cells: a stray "No ID" cell must not hide it, and its row is listed
  bool mostlyDigits(int c) {
    final cells = cellsOf(c);
    return cells.where(_digits.hasMatch).length * 2 > cells.length;
  }

  // a row-number column counts 1, 2, 3 (or from 0): the ID is not it unless nothing else could be
  bool counts(int c) {
    final n = [for (final s in cellsOf(c)) int.tryParse(s)];
    return n.length >= 2 && !n.contains(null) && n.first! <= 1 && [for (final (i, v) in n.indexed) v == n.first! + i].every((b) => b);
  }

  // headed ID or LRN first; No., Num or Number only if neither is found, and then not a running count
  final numbered = findAll((w) => w.any({'no', 'num', 'number'}.contains));
  final id = find((w) => w.any({'id', 'lrn'}.contains)) ??
      numbered.where((c) => !counts(c)).firstOrNull ??
      [for (var c = 0; c < width; c++) if (mostlyDigits(c) && !counts(c)) c].firstOrNull ??
      numbered.firstOrNull;
  final last = find((w) => w.any({'last', 'surname', 'family'}.contains));
  final first = find((w) => w.any({'first', 'given', 'forename'}.contains));
  var name = last != null || first != null ? null : find((w) => w.any({'name', 'student', 'learner', 'pupil'}.contains) && !w.contains('id'), not: id);
  // by contents: an ID column is digits in every shown cell, a name column has letters
  if (name == null && last == null && first == null) {
    name = [for (var c = 0; c < width; c++) if (c != id && all(c, (s) => s.contains(RegExp(r'[^\d\s]')))) c].firstOrNull;
  }
  return ColumnGuess(idCol: id, nameCol: name, lastCol: last, firstCol: first, startRow: start);
}

/// The students in [rows] from the chosen columns, and every row left out. Two name columns make "Last, First".
/// A student whose ID is in [removedIdKeys] (by `studentIdKey`) is marked as returning; one in [existingIdKeys], as existing.
ParsedList parseClassList(List<List<String>> rows, ColumnGuess cols, {required Set<String> removedIdKeys, Set<String> existingIdKeys = const {}}) {
  final students = <ImportedStudent>[];
  final problems = ImportProblems();
  final seen = <String>{}; // by studentIdKey
  for (var i = cols.startRow; i < rows.length; i++) {
    final row = rows[i];
    if (isHiddenRow(row)) continue;
    final id = _at(row, cols.idCol);
    final last = _at(row, cols.lastCol), first = _at(row, cols.firstCol);
    final name = cols.lastCol != null || cols.firstCol != null ? [last, first].where((s) => s.isNotEmpty).join(', ') : _at(row, cols.nameCol);
    if (id.isEmpty) {
      problems.emptyRows.add(i + 1);
    } else if (_unreadableWhy[id] case final why?) {
      problems.unreadable[i + 1] = why;
    } else if (!_digits.hasMatch(id)) {
      problems.badIds.add(i + 1);
    } else if (name.isEmpty) {
      problems.noNames.add(i + 1);
    } else if (!seen.add(studentIdKey(id))) {
      problems.duplicates.add(id);
      problems.duplicateRows[i + 1] = id;
    } else {
      students.add(ImportedStudent(id, name, returning: removedIdKeys.contains(studentIdKey(id)), existing: existingIdKeys.contains(studentIdKey(id))));
    }
  }
  final lengths = {for (final s in students) s.studentId.length};
  problems.mixedIdLengths = lengths.length > 1;
  problems.longestId = lengths.fold(0, (m, n) => n > m ? n : m);
  return (students: students, problems: problems);
}

/// A class list from CSV text: `id,name` per row, an optional header row first.
ParsedList parseClassListCsv(String text) {
  final rows = csvRows(text);
  return parseClassList(rows, guessColumns(rows, findHeadingRow(rows)), removedIdKeys: const {});
}
