/// The backup file: a workbook a teacher can read, with the whole database inside as an extra part.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import '../widgets/charts.dart' show shownPercent;
import 'db.dart';
import 'quiz_data.dart';
import 'report.dart';

const backupPart = 'bubblelibre/backup.sqlite';

const _ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _pkgRels = 'http://schemas.openxmlformats.org/package/2006/relationships';
const _docRels = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _xmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

const _readMe = [
  'Keep this file as it is. Saving it in Excel can remove the backup inside. To edit numbers, use Save As to make a copy.',
  'BubbleLibre backup',
  'To bring this data back, choose Restore from a file in the app\'s Settings.',
  'Restoring brings back what was saved; edits made in the spreadsheet aren\'t restored.',
  'A sheet not yet matched to a student is in the backup but not on the Scores sheet.',
  'This file holds full student names and IDs. Share it only with school staff.',
];

final _notXml = RegExp(r'[^\t\n\r -퟿-�\u{10000}-\u{10FFFF}]', unicode: true);

/// A String is always written as text, so an ID keeps its zeros and a leading = never runs. Null leaves the cell empty.
String _sheetXml(List<List<Object?>> rows) {
  final out = StringBuffer('$_xmlHead<worksheet xmlns="$_ns"><sheetData>');
  for (final (r, row) in rows.indexed) {
    out.write('<row r="${r + 1}">');
    for (final (c, value) in row.indexed) {
      final at = '${String.fromCharCode(65 + c)}${r + 1}';
      switch (value) {
        case num():
          out.write('<c r="$at"><v>$value</v></c>');
        case String():
          final text = const HtmlEscape(HtmlEscapeMode.element).convert(value.replaceAll(_notXml, ''));
          out.write('<c r="$at" t="inlineStr"><is><t xml:space="preserve">$text</t></is></c>');
      }
    }
    out.write('</row>');
  }
  out.write('</sheetData></worksheet>');
  return out.toString();
}

/// As the app shows it.
num? _shown(double? v) => v == null ? null : num.parse(fmtNum(v));

String? _day(DateTime? d) => d?.toIso8601String().substring(0, 10);

Future<Map<String, List<List<Object?>>>> _sheets(AppDb db) async {
  final bad = <String>{}; // quizzes and sheets left out: they are still in the database part
  final classes = <List<Object?>>[['Class', 'Students', 'Quizzes']];
  final students = <List<Object?>>[['Class', 'Student', 'ID']];
  final scores = <List<Object?>>[['Class', 'Student', 'ID', 'Quiz', 'Date', 'Score', 'Max', 'Percent', 'Result']];
  for (final c in await db.allClassLists()) {
    final reports = await classReports(db, c.id, onBad: bad.add);
    classes.add([c.name, reports.length, (await db.quizzesOfClass(c.id)).length]);
    for (final report in reports) {
      final s = report.student;
      students.add([c.name, s.name, s.studentId]);
      for (final r in report.rows) {
        final percent = r.percent;
        scores.add([
          c.name, s.name, s.studentId, r.quiz.name, _day(r.date), _shown(r.right), _shown(r.total),
          percent == null ? null : shownPercent(percent, r.quiz.passPercent),
          report.resultLabel(r),
        ]);
      }
    }
  }
  return {
    'Read me': [
      for (final line in _readMe) [line],
      if (bad.isNotEmpty) ['${bad.length} ${bad.length == 1 ? 'row' : 'rows'} could not be shown here. They are still in the backup.'],
    ],
    'Classes': classes,
    'Students': students,
    'Quizzes': [
      ['Quiz', 'Date', 'Questions', 'Classes', 'Pass mark', 'Answer key', 'Sheets'],
      for (final q in await quizSummaries(db, onBad: bad.add))
        [
          q.quiz.name, _day(q.day), q.questions, q.classes.map((c) => c.list.name).join(', '), q.quiz.passPercent,
          q.quiz.keyJson == null ? 'Not set' : 'Set', q.sheets.length,
        ],
    ],
    'Scores': scores,
  };
}

Map<String, String> _parts(Map<String, List<List<Object?>>> sheets) {
  final names = sheets.keys.toList();
  String path(int i) => 'worksheets/sheet${i + 1}.xml';
  return {
    '[Content_Types].xml': '$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '${[for (var i = 0; i < names.length; i++) '<Override PartName="/xl/${path(i)}" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '<Override PartName="/$backupPart" ContentType="application/vnd.sqlite3"/>'
        '</Types>',
    '_rels/.rels': '$_xmlHead<Relationships xmlns="$_pkgRels">'
        '<Relationship Id="rId1" Type="$_docRels/officeDocument" Target="xl/workbook.xml"/>'
        '<Relationship Id="rId2" Type="urn:bubblelibre:relationship:backup" Target="$backupPart"/>'
        '</Relationships>',
    'xl/workbook.xml': '$_xmlHead<workbook xmlns="$_ns" xmlns:r="$_docRels"><fileSharing readOnlyRecommended="1"/><sheets>'
        '${[for (final (i, name) in names.indexed) '<sheet name="$name" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '$_xmlHead<Relationships xmlns="$_pkgRels">'
        '${[for (var i = 0; i < names.length; i++) '<Relationship Id="rId${i + 1}" Type="$_docRels/worksheet" Target="${path(i)}"/>'].join()}'
        '</Relationships>',
    for (final (i, name) in names.indexed) 'xl/${path(i)}': _sheetXml(sheets[name]!),
  };
}

// Streamed: the database goes through the zip in chunks, and not on the UI thread.
Future<void> _zip(Map<String, String> parts, String dbPath, String path) => Isolate.run(() async {
      final zip = ZipFileEncoder()..create(path);
      try {
        parts.forEach((name, xml) => zip.addArchiveFile(ArchiveFile.string(name, xml)));
        await zip.addFile(File(dbPath), backupPart);
      } finally {
        await zip.close();
      }
    });

/// Writes the workbook to [path], with a whole copy of the database, photos included, inside.
Future<void> writeBackupXlsx(AppDb db, String path) async {
  final snapshot = File('$path.sqlite');
  try {
    await db.backupTo(snapshot.path);
    await _zip(_parts(await _sheets(db)), snapshot.path, path);
  } finally {
    if (await snapshot.exists()) await snapshot.delete();
  }
}

/// True for a workbook, whole or not; an old backup is a bare sqlite file.
Future<bool> isZipFile(String path) async {
  final head = await File(path).openRead(0, 4).expand((chunk) => chunk).toList();
  return head.length == 4 && head[0] == 0x50 && head[1] == 0x4B && head[2] == 0x03 && head[3] == 0x04;
}

/// Writes the database inside the workbook at [xlsx] to [dest]; false if it holds none. Throws a
/// [FormatException] if the file is damaged, checksum included: sqlite's own check does not read a photo's bytes.
Future<bool> extractBackupDb(String xlsx, String dest) => Isolate.run(() {
      final input = InputFileStream(xlsx);
      try {
        final part = ZipDecoder().decodeStream(input, verify: true).findFile(backupPart);
        if (part == null) return false;
        final output = OutputFileStream(dest);
        try {
          part.writeContent(output);
        } finally {
          output.closeSync();
        }
        return true;
      } finally {
        input.closeSync();
      }
    });
