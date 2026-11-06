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

/// Excel holds at most 32,767 characters in a cell.
const _maxCell = 32767;

/// What looks like an escaped character code (_x0041_) in text, which Excel would turn into that character.
final _looksEscaped = RegExp(r'_x[0-9A-Fa-f]{4}_');

String _cellText(String value) {
  var text = value.replaceAll(_notXml, '');
  if (text.length > _maxCell) {
    // Not between the halves of a surrogate pair.
    final cut = (text.codeUnitAt(_maxCell - 1) & 0xFC00) == 0xD800 ? _maxCell - 1 : _maxCell;
    text = text.substring(0, cut);
  }
  return const HtmlEscape(HtmlEscapeMode.element).convert(text.replaceAllMapped(_looksEscaped, (m) => '_x005F${m[0]}'));
}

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
          final text = _cellText(value);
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
    final reports = await classReports(db, c.id, includeRemoved: true, onBad: bad.add);
    classes.add([c.name, reports.where((r) => r.student.removedAt == null).length, (await db.quizzesOfClass(c.id)).length]);
    for (final report in reports) {
      final s = report.student;
      final removed = s.removedAt != null;
      if (!removed) students.add([c.name, s.name, s.studentId]);
      // a removed student keeps the rows of the quizzes they have a sheet for, and no others
      for (final r in report.rows.where((r) => !removed || r.sheetId != null)) {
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

// The XML is built from plain rows and the database goes through the zip in chunks, both off the UI thread.
Future<void> _zip(Map<String, List<List<Object?>>> sheets, String dbPath, String path) => Isolate.run(() async {
      final zip = ZipFileEncoder()..create(path);
      try {
        _parts(sheets).forEach((name, xml) => zip.addArchiveFile(ArchiveFile.string(name, xml)));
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
    await _zip(await _sheets(db), snapshot.path, path);
  } finally {
    if (await snapshot.exists()) await snapshot.delete();
  }
}

/// True for a workbook, whole or not; an old backup is a bare sqlite file.
Future<bool> isZipFile(String path) async {
  final head = await File(path).openRead(0, 4).expand((chunk) => chunk).toList();
  return head.length == 4 && head[0] == 0x50 && head[1] == 0x4B && head[2] == 0x03 && head[3] == 0x04;
}

/// A real backup that is cut short or fails its checksum.
class DamagedBackup extends FormatException {
  const DamagedBackup() : super('damaged backup');
}

/// The database inside needs more room than the phone has free.
class NotEnoughSpace implements Exception {
  const NotEnoughSpace();
}

class _TooLarge extends FormatException {
  _TooLarge(int size) : super('backup too large: $size');
}

const _twoGb = 2 * 1024 * 1024 * 1024;

/// Whether a zip that can't be read names the workbook or the backup part, as a cut-short backup still does in
/// its local headers (the central directory at the end is what a cut loses).
Future<bool> _looksLikeWorkbook(String path) async {
  final names = ['xl/workbook.xml', backupPart].map(ascii.encode).toList();
  final keep = names.map((n) => n.length).reduce((a, b) => a > b ? a : b) - 1;
  var tail = <int>[];
  await for (final chunk in File(path).openRead()) {
    final window = [...tail, ...chunk];
    for (final name in names) {
      for (var i = 0; i + name.length <= window.length; i++) {
        var j = 0;
        while (j < name.length && window[i + j] == name[j]) {
          j++;
        }
        if (j == name.length) return true;
      }
    }
    tail = window.sublist(window.length > keep ? window.length - keep : 0);
  }
  return false;
}

/// Writes the database inside the workbook at [xlsx] to [dest]; false if it holds none. A part declared bigger
/// than [maxBytes] is a [FormatException]; bigger than [freeBytes], when known, is [NotEnoughSpace]: neither is
/// written. A real backup that is cut short or fails its checksum throws [DamagedBackup], any other bad zip a
/// [FormatException]; sqlite's own check does not read a photo's bytes, so the checksum matters.
Future<bool> extractBackupDb(String xlsx, String dest, {int? freeBytes, int maxBytes = _twoGb}) async {
  try {
    return await Isolate.run(() {
      final input = InputFileStream(xlsx);
      try {
        final decoder = ZipDecoder();
        final archive = decoder.decodeStream(input, verify: true);
        // The archive keeps one of two same-named entries; which is the backup is a guess, so neither is restored.
        if (decoder.directory.fileHeaders.where((h) => h.filename == backupPart).length > 1) {
          throw const FormatException('two backup parts');
        }
        final part = archive.findFile(backupPart);
        if (part == null) return false;
        if (part.size > maxBytes) throw _TooLarge(part.size);
        if (freeBytes != null && part.size > freeBytes) throw const NotEnoughSpace();
        final output = OutputFileStream(dest);
        try {
          part.writeContent(output);
        } on FormatException {
          throw const DamagedBackup();
        } finally {
          output.closeSync();
        }
        return true;
      } finally {
        input.closeSync();
      }
    });
  } on DamagedBackup {
    rethrow;
  } on _TooLarge {
    rethrow;
  } on FormatException {
    if (await _looksLikeWorkbook(xlsx)) throw const DamagedBackup();
    rethrow;
  }
}
