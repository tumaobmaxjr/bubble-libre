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
  'Keep this file as it is. To restore your data later, use the file exactly as the app made it. To edit or print, save a copy first.',
  'To bring this data back, choose Restore from a file in the app\'s Settings.',
  'Restoring brings back what was saved; edits made in the spreadsheet aren\'t restored.',
  'Classes, Students and Quizzes list what is on the phone. Scores has a row for each student on each quiz their class list uses, with the columns Class, Last name, First name, Student ID, Quiz, Quiz date, Score, Out of, Percent and Result.',
  'Result is Passed, Below pass mark, Missed, Not scanned, To check, Excused or Exempt, using each quiz\'s own pass mark. Missed means no sheet once the class\'s quiz is Done: it counts as 0. Not scanned means no sheet yet. Not on the list yet means the student was added after the class took the quiz: it is in none of that quiz\'s numbers. A sheet with anything still to check, or a quiz with no key, shows no score. A student with more than one try shows the one that counts. Excused and Exempt are marks the teacher set on a student with no sheet: they are not missing and have no score.',
  'A student who was removed but has a sheet stays on Scores, with Removed after their result. A sheet not yet matched to a student has its own row, with no name.',
  'This file holds full student names and IDs. Share it only with school staff.',
];

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December',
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

/// Styles by index, in styles.xml: 1 heading, 2 title, 3 banded row, 4 label, 5 percent, 6 banded percent, 7 table cell,
/// 8 and 9 red bold (plain, banded), 10 and 11 grey (plain, banded), 12 right-aligned heading. Table cells have a thin grey border.
const _styles = '$_xmlHead<styleSheet xmlns="$_ns">'
    '<numFmts count="1"><numFmt numFmtId="164" formatCode="0&quot;%&quot;"/></numFmts>'
    '<fonts count="6"><font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
    '<font><b/><sz val="20"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFB3261E"/><name val="Calibri"/></font><font><sz val="11"/><color rgb="FF5A5F65"/><name val="Calibri"/></font></fonts>'
    '<fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF1B1E21"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFF2F3F0"/></patternFill></fill></fills>'
    '<borders count="3"><border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left style="thin"><color rgb="FFC9CCD0"/></left><right style="thin"><color rgb="FFC9CCD0"/></right><top style="thin"><color rgb="FFC9CCD0"/></top><bottom style="thin"><color rgb="FFC9CCD0"/></bottom><diagonal/></border>'
    '<border><left style="thin"><color rgb="FF1B1E21"/></left><right style="thin"><color rgb="FF1B1E21"/></right><top style="thin"><color rgb="FF1B1E21"/></top><bottom style="thin"><color rgb="FF1B1E21"/></bottom><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="13"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '<xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="4" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="4" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="5" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="5" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right"/></xf></cellXfs>'
    '</styleSheet>';

/// A tab: the rows, the index of its heading row, if it has one (the rows above it are the title block), and
/// the column shown with a % sign, if any.
typedef _Tab = ({List<List<Object?>> rows, int? head, int? percent});

/// A String is always written as text, so an ID keeps its zeros and a leading = never runs. Null leaves the cell empty.
String _sheetXml(_Tab tab) {
  final head = tab.head;
  final widths = <int>[];
  for (final row in tab.rows.skip(head ?? tab.rows.length)) {
    for (final (c, v) in row.indexed) {
      if (widths.length <= c) widths.add(0);
      if (v != null && '$v'.length > widths[c]) widths[c] = '$v'.length;
    }
  }
  final out = StringBuffer('$_xmlHead<worksheet xmlns="$_ns">');
  if (head != null) {
    out.write('<sheetViews><sheetView workbookViewId="0"><pane ySplit="${head + 1}" topLeftCell="A${head + 2}" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>');
  }
  if (head != null) out.write('<sheetFormatPr defaultRowHeight="22.5" customHeight="1"/>');
  // shortcut: width is the longest cell, capped, not measured text; upgrade if Excel clips real names.
  out.write('<cols>${[
    for (final (c, w) in (head == null ? [100] : widths.map((w) => (w + 3).clamp(10, 50))).indexed)
      '<col min="${c + 1}" max="${c + 1}" width="$w" customWidth="1"/>'
  ].join()}</cols><sheetData>');
  // columns of numbers get right-aligned headings
  final numeric = {
    for (final row in tab.rows.skip((head ?? tab.rows.length) + 1))
      for (final (c, v) in row.indexed)
        if (v is num) c
  };
  for (final (r, row) in tab.rows.indexed) {
    // style: title, label cells of the info line, heading, then every other data row banded
    final style = r == 0 ? 2 : r == head ? 1 : head != null && r > head && (r - head).isEven ? 3 : 0;
    out.write('<row r="${r + 1}">');
    for (final (c, value) in row.indexed) {
      final at = '${String.fromCharCode(65 + c)}${r + 1}';
      final banded = style == 3;
      final inTable = head != null && r > head;
      // the Result words that stand out: red bold, or grey
      final word = inTable && value is String ? (value.startsWith('Below pass mark') ? 8 : value.startsWith('Not scanned') || value.startsWith('Not on the list') ? 10 : 0) : 0;
      final look = r >= 1 && r <= 3 && c == 0 ? 4
          : r == head && numeric.contains(c) ? 12
          : c == tab.percent && inTable ? (banded ? 6 : 5)
          : word != 0 ? word + (banded ? 1 : 0)
          : inTable && !banded ? 7
          : style;
      final s = look == 0 ? '' : ' s="$look"';
      switch (value) {
        case num():
          out.write('<c r="$at"$s><v>$value</v></c>');
        case String():
          final text = _cellText(value);
          out.write('<c r="$at"$s t="inlineStr"><is><t xml:space="preserve">$text</t></is></c>');
        case null when look != 0:
          out.write('<c r="$at"$s/>'); // so the heading and bands run unbroken
        case null:
      }
    }
    out.write('</row>');
  }
  out.write('</sheetData></worksheet>');
  return out.toString();
}

/// As the app shows it.
num? _shown(double? v) => v == null ? null : num.parse(fmtNum(v));

String? _day(DateTime? d) => d == null ? null : '${_months[d.month - 1].substring(0, 3)} ${d.day}, ${d.year}';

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
      ['Saved on', '${_months[now.month - 1]} ${now.day}, ${now.year}'],
      [], // the gap before the table
    ];

Future<Map<String, _Tab>> _sheets(AppDb db, String? school, String? teacher) async {
  final now = DateTime.now();
  _Tab tab(String title, List<List<Object?>> rows, {int? percent}) =>
      (rows: [..._top(title, school, teacher, now), ...rows], head: 5, percent: percent);
  final bad = <String>{}; // quizzes and sheets left out: they are still in the database part
  final classes = <List<Object?>>[['Class', 'Students', 'Quizzes']];
  final students = <List<Object?>>[['Class', 'Student', 'ID']];
  final scores = <List<Object?>>[
    ['Class', 'Last name', 'First name', 'Student ID', 'Quiz', 'Quiz date', 'Score', 'Out of', 'Percent', 'Result'],
  ];
  final outOf = <int, num?>{};
  for (final c in await db.allClassLists()) {
    final reports = await classReports(db, c.id, includeRemoved: true, onBad: bad.add);
    final quizzes = await db.quizzesOfClass(c.id);
    classes.add([c.name, reports.where((r) => r.student.removedAt == null).length, quizzes.length]);
    for (final q in quizzes) {
      final key = quizParses(q) ? keyOf(q) : null;
      outOf[q.id] = key == null ? null : _shown(maxScoreOf(key));
    }
    for (final report in reports) {
      final s = report.student;
      final removed = s.removedAt != null;
      if (!removed) students.add([c.name, s.name, s.studentId]);
      final (last, first) = _lastFirst(lastFirst(s.name));
      // a removed student keeps the rows of the quizzes they have a sheet for, and no others
      for (final r in report.rows.where((r) => !removed || r.sheetId != null)) {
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
    'Read me': (
      rows: [
        ..._top('BubbleLibre backup', school, teacher, now),
        for (final line in _readMe) [line],
        if (bad.isNotEmpty) ['${bad.length} ${bad.length == 1 ? 'row' : 'rows'} could not be shown here. They are still in the backup.'],
      ],
      head: null,
      percent: null,
    ),
    'Classes': tab('Classes', classes),
    'Students': tab('Students', students),
    'Quizzes': tab('Quizzes', [
      ['Quiz', 'Date', 'Questions', 'Classes', 'Pass mark', 'Answer key', 'Sheets'],
      for (final q in summaries)
        [
          q.quiz.name, _day(q.day), q.questions, q.classes.map((c) => c.list.name).join(', '), q.quiz.passPercent,
          q.quiz.keyJson == null ? 'Not set' : 'Set', q.own.length,
        ],
    ]),
    'Scores': tab('Scores', scores, percent: 8),
  };
}

Map<String, String> _parts(Map<String, _Tab> sheets) {
  final names = sheets.keys.toList();
  String path(int i) => 'worksheets/sheet${i + 1}.xml';
  return {
    '[Content_Types].xml': '$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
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
        '<Relationship Id="rId${names.length + 1}" Type="$_docRels/styles" Target="styles.xml"/>'
        '</Relationships>',
    'xl/styles.xml': _styles,
    for (final (i, name) in names.indexed) 'xl/${path(i)}': _sheetXml(sheets[name]!),
  };
}

// The XML is built from plain rows and the database goes through the zip in chunks, both off the UI thread.
Future<void> _zip(Map<String, _Tab> sheets, String dbPath, String path) => Isolate.run(() async {
      final zip = ZipFileEncoder()..create(path);
      try {
        _parts(sheets).forEach((name, xml) => zip.addArchiveFile(ArchiveFile.string(name, xml)));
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
