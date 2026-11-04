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
  const ImportedStudent(this.studentId, this.name);
  final String studentId; // text: "004217" stays "004217"
  final String name;
}

/// Rows not imported, so nothing is dropped without the teacher seeing it. Row numbers count
/// from 1, as a spreadsheet shows them.
class ImportProblems {
  final duplicates = <String>[]; // IDs seen before; the first row with the ID is kept
  final emptyRows = <int>[]; // rows with no ID
  final badIds = <int>[]; // rows whose ID is not all digits
  final noNames = <int>[]; // rows with an ID but no name

  bool get isEmpty => duplicates.isEmpty && emptyRows.isEmpty && badIds.isEmpty && noNames.isEmpty;
}

final _digits = RegExp(r'^\d+$');

/// A class list from CSV text: `id,name` per row, an optional header row first.
({List<ImportedStudent> students, ImportProblems problems}) parseClassListCsv(String text) {
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final rows = Csv(skipEmptyLines: false).decode(text);
  // A trailing newline decodes as one last empty row; it is not a row the teacher wrote.
  while (rows.isNotEmpty && rows.last.every((f) => '$f'.trim().isEmpty)) {
    rows.removeLast();
  }
  final students = <ImportedStudent>[];
  final problems = ImportProblems();
  final seen = <String>{}; // by studentIdKey
  for (var i = 0; i < rows.length; i++) {
    final id = rows[i].isEmpty ? '' : '${rows[i][0]}'.trim();
    final name = rows[i].length < 2 ? '' : '${rows[i][1]}'.trim();
    if (i == 0 && !id.contains(RegExp(r'\d'))) continue; // header row
    if (id.isEmpty) {
      problems.emptyRows.add(i + 1);
    } else if (!_digits.hasMatch(id)) {
      problems.badIds.add(i + 1);
    } else if (name.isEmpty) {
      problems.noNames.add(i + 1);
    } else if (!seen.add(studentIdKey(id))) {
      problems.duplicates.add(id);
    } else {
      students.add(ImportedStudent(id, name));
    }
  }
  return (students: students, problems: problems);
}
