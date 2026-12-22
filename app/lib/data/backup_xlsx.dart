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
import 'xlsx_writer.dart';

const backupPart = 'bubblelibre/backup.sqlite';

const _readMe = [
  'Keep this file as it is. To restore your data later, use the file exactly as the app made it. To edit or print, save a copy first.',
  'To bring this data back, choose Restore in the app\'s Settings.',
  'Restoring brings back what was saved; edits made in the spreadsheet aren\'t restored.',
  'Classes, Students and Quizzes list what is on the phone. Scores has a row for each student on each quiz their class list uses, with the columns Class, Last name, First name, Student ID, Quiz, Quiz date, Score, Out of, Percent and Result.',
  'Result is Passed, Below pass mark, Missed, Not scanned, To check, Excused or Exempt, using each quiz\'s own pass mark. Missed means no sheet once the class\'s quiz is Done: it counts as 0. Not scanned means no sheet yet. Not on the list yet means the student was added after the class took the quiz: it is in none of that quiz\'s numbers. A sheet with anything still to check, or a quiz with no key, shows no score. A student with more than one try shows the one that counts. Excused and Exempt are marks the teacher set on a student with no sheet: they are not missing and have no score. A result the teacher typed for a student with no sheet shows its score like any other; the note under Scores lists them.',
  'A student who was removed but has a sheet stays on Scores, with Removed after their result. A sheet not yet matched to a student has its own row, with no name.',
  'This file holds full student names and IDs. Share it only with school staff.',
];

/// As the app shows it.
num? _shown(double? v) => v == null ? null : num.parse(fmtNum(v));

String? _day(DateTime? d) => d == null ? null : '${monthName(d.month).substring(0, 3)} ${d.day}, ${d.year}';

/// "Last, First" splits at the first comma; any other name stays whole in Last name, as a guess would get "Dela Cruz" wrong.
(String, String?) _lastFirst(String name) {
  final comma = name.indexOf(',');
  return comma < 0 ? (name, null) : (name.substring(0, comma).trim(), name.substring(comma + 1).trim());
}

/// The report's results in the words the Scores tab uses; only Passed, Below pass mark and Missed have a score.
String _result(ReportRow row) => switch (row.result) {
      ReportResult.passed => 'Passed',
      ReportResult.below => 'Below pass mark',
      ReportResult.missed when row.countsAsZero => 'Missed',
      ReportResult.notScanned when row.notOnList => 'Not on the list yet',
      ReportResult.missed || ReportResult.notScanned => 'Not scanned',
      ReportResult.toCheck || ReportResult.noKey || ReportResult.notMatched => 'To check',
      ReportResult.excused => 'Excused',
      ReportResult.exempt => 'Exempt',
    };

/// The title, School, Teacher and date lines every readable tab starts with, one label and value to a line so a long name has room.
List<List<Object?>> _top(String title, String? school, String? teacher, DateTime now) => [
      [title],
      ['School', school],
      ['Teacher', teacher],
      ['Saved on', '${monthName(now.month)} ${now.day}, ${now.year}'],
      [], // the gap before the table
    ];

Future<Map<String, XlsxTab>> _sheets(AppDb db, String? school, String? teacher) async {
  final now = DateTime.now();
  XlsxTab tab(String title, List<List<Object?>> rows, {int? percent}) =>
      XlsxTab([..._top(title, school, teacher, now), ...rows], head: 5, percent: percent);
  final bad = <String>{}; // quizzes and sheets left out: they are still in the database part
  final classes = <List<Object?>>[['Class', 'Students', 'Quizzes']];
  final students = <List<Object?>>[['Class', 'Student', 'ID']];
  final scores = <List<Object?>>[
    ['Class', 'Last name', 'First name', 'Student ID', 'Quiz', 'Quiz date', 'Score', 'Out of', 'Percent', 'Result'],
  ];
  final outOf = <int, num?>{};
  final typed = <String>[]; // the Scores cells are plain numbers, so a note names the typed ones
  for (final c in await db.allClassLists()) {
    final reports = await classReports(db, c.id, includeRemoved: true, onBad: bad.add);
    final quizzes = await db.quizzesOfClass(c.id);
    classes.add([c.name, reports.where((r) => r.student.removedAt == null).length, quizzes.length]);
    for (final MapEntry(key: id, value: keys) in (await keysOfAll(db, quizzes.where(quizParses))).entries) {
      final total = keys.total;
      outOf[id] = total == null ? null : _shown(total);
    }
    for (final report in reports) {
      final s = report.student;
      final removed = s.removedAt != null;
      if (!removed) students.add([c.name, s.name, s.studentId]);
      final (last, first) = _lastFirst(lastFirst(s.name));
      // a removed student keeps the rows of the quizzes they have a sheet for, and no others
      for (final r in report.rows.where((r) => !removed || r.sheetId != null)) {
        if (r.typed) typed.add('${first == null || first.isEmpty ? last : '$last, $first'} (${r.quiz.name})');
        final scored = r.result == ReportResult.passed || r.result == ReportResult.below || r.countsAsZero;
        final percent = r.percent;
        scores.add([
          c.name, last, first, s.studentId, r.quiz.name, _day(r.date), scored ? _shown(r.right) : null, scored && r.total != null ? _shown(r.total) : outOf[r.quiz.id], // the counted try's own total
          scored && percent != null ? shownPercent(percent, r.quiz.passPercent) : null,
          removed ? '${_result(r)} (Removed)' : _result(r),
        ]);
      }
    }
    // a sheet no student owns yet: no score, since whose it is is still to check
    final shown = {for (final q in quizzes) if (!bad.contains('q${q.id}')) q.id: q};
    for (final sheet in await db.sheetsOfClass(c.id)) {
      final q = shown[sheet.quizId];
      if (sheet.studentRowId != null || q == null || bad.contains('s${sheet.id}')) continue;
      String? read;
      try {
        read = clearlyReadId(sheet);
      } catch (_) {
        bad.add('s${sheet.id}');
        continue;
      }
      scores.add([c.name, null, null, read, q.name, _day(quizDay(q)), null, outOf[q.id], null, 'To check']);
    }
  }
  // before the notice, which counts what these leave out
  final summaries = await quizSummaries(db, onBad: bad.add);
  return {
    'Read me': XlsxTab(
      [
        ..._top('BubbleLibre backup', school, teacher, now),
        for (final line in _readMe) [line],
        if (bad.isNotEmpty) ['${bad.length} ${bad.length == 1 ? 'row' : 'rows'} could not be shown here. They are still in the backup.'],
      ],
    ),
    'Classes': tab('Classes', classes),
    'Students': tab('Students', students),
    'Quizzes': tab('Quizzes', [
      ['Quiz', 'Date', 'Questions', 'Classes', 'Pass mark', 'Answer key', 'Sheets'],
      for (final q in summaries)
        [
          q.quiz.name, _day(q.day), q.questions, q.classes.map((c) => c.list.name).join(', '), q.quiz.passPercent,
          q.keys.none ? 'Not set' : q.keys.missing.isEmpty ? 'Set' : setKeysLine(q.keys), q.own.length,
        ],
    ]),
    'Scores': tab('Scores', [...scores, if (typed.isNotEmpty) ...[[], ['\u270E Typed: ${typed.join(', ')}']]], percent: 8),
  };
}

// The XML is built from plain rows and the database goes through the zip in chunks, both off the UI thread.
Future<void> _zip(Map<String, XlsxTab> sheets, String dbPath, String path) => Isolate.run(() async {
      final zip = ZipFileEncoder()..create(path);
      try {
        workbookParts(sheets,
                readOnly: true,
                extraTypes: '<Override PartName="/$backupPart" ContentType="application/vnd.sqlite3"/>',
                extraRootRels: '<Relationship Id="rId2" Type="urn:bubblelibre:relationship:backup" Target="$backupPart"/>')
            .forEach((name, xml) => zip.addArchiveFile(ArchiveFile.string(name, xml)));
        await zip.addFile(File(dbPath), backupPart);
      } finally {
        await zip.close();
      }
    });

/// Writes the workbook to [path], with a whole copy of the database, photos included, inside.
/// [school] and [teacher] go at the top of each tab; blank is left empty.
Future<void> writeBackupXlsx(AppDb db, String path, {String? school, String? teacher}) async {
  final snapshot = File('$path.sqlite');
  try {
    await db.backupTo(snapshot.path);
    String? blank(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
    await _zip(await _sheets(db, blank(school), blank(teacher)), snapshot.path, path);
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
