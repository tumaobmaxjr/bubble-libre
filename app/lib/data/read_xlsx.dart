/// Reading a teacher's own Excel file, which is untrusted, into plain rows of text; and the blank class list template.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'import_csv.dart';

/// A file that can't be imported, with what to tell the teacher.
class ImportFileProblem implements Exception {
  const ImportFileProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

const _damaged = ImportFileProblem("This file can't be read. It may be damaged. Open it in Excel, save it again as .xlsx, and try again.");

// shortcut: backup extraction allows 2 GB, but this is read into memory; a class list is far smaller. Raise if a real file is refused.
const _maxXlsxBytes = 50 * 1024 * 1024;

const _maxRows = 1048576, _maxCols = 16384; // Excel's own limits

/// The tabs of a class list file, off the UI thread: a workbook (or an old or protected one, which says why it can't be read),
/// else CSV text as one tab.
Future<Map<String, List<List<String>>>> readListFile(Uint8List bytes) async {
  final zip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B;
  if (zip || _isOle(bytes)) return Isolate.run(() => readXlsx(bytes));
  return {'': csvRows(decodeCsvBytes(bytes))};
}

/// True for the old Excel and password-protected Excel container, which are not zip files.
bool _isOle(Uint8List b) => b.length >= 8 && b[0] == 0xD0 && b[1] == 0xCF && b[2] == 0x11 && b[3] == 0xE0;

bool _hasBytes(Uint8List b, List<int> needle) {
  for (var i = 0; i + needle.length <= b.length; i++) {
    if (b[i] == needle[0] && needle.indexed.every((e) => b[i + e.$1] == e.$2)) return true;
  }
  return false;
}

/// Visible tab name to rows of text, for each visible tab; hidden rows are left out. Number cells become whole digits when
/// they are whole numbers (so 1.04E+11 is 104000000000) and stay as typed otherwise, for the caller to report.
/// Throws [ImportFileProblem] for an old, password-protected, damaged or too-large file.
Map<String, List<List<String>>> readXlsx(Uint8List bytes, {int maxBytes = _maxXlsxBytes}) {
  if (_isOle(bytes)) {
    if (_hasBytes(bytes, 'EncryptedPackage'.codeUnits.expand((c) => [c, 0]).toList())) {
      throw const ImportFileProblem('This file is password protected. Open it in Excel, remove the password, save it, and try again.');
    }
    throw const ImportFileProblem('This is an old .xls file. Open it in Excel, choose Save As, pick .xlsx, and try again.');
  }
  try {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    var total = 0;
    for (final f in archive) {
      total += f.size;
    }
    if (total > maxBytes) throw const ImportFileProblem('This file is too big to import.');
    XmlDocument part(String name) {
      final f = archive.findFile(name);
      if (f == null) throw _damaged;
      return XmlDocument.parse(utf8.decode(f.readBytes()!));
    }

    final rels = {
      for (final r in part('xl/_rels/workbook.xml.rels').findAllElements('Relationship')) r.getAttribute('Id'): r.getAttribute('Target'),
    };
    final shared = archive.findFile('xl/sharedStrings.xml') == null
        ? const <String>[]
        : [for (final si in part('xl/sharedStrings.xml').findAllElements('si')) _text(si)];
    final out = <String, List<List<String>>>{};
    for (final tab in part('xl/workbook.xml').findAllElements('sheet')) {
      if ((tab.getAttribute('state') ?? 'visible') != 'visible') continue;
      final target = rels[tab.attributes.firstWhere((a) => a.name.local == 'id').value];
      if (target == null) throw _damaged;
      final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
      out[tab.getAttribute('name')!] = _rows(part(path), shared);
    }
    if (out.isEmpty) throw const ImportFileProblem('There is nothing to import in this file.');
    return out;
  } on ImportFileProblem {
    rethrow;
  } on Object {
    // not a zip, cut short, a bad checksum or XML that doesn't parse
    throw _damaged;
  }
}

/// Every text part of a string item, but not its phonetic guide.
String _text(XmlElement? e) => e == null ? '' :
    [for (final t in e.findAllElements('t')) if (!t.ancestors.whereType<XmlElement>().any((a) => a.name.local == 'rPh')) t.innerText].join();

final _escapedChar = RegExp(r'_x([0-9A-Fa-f]{4})_');

/// Excel writes _x005F_ for a literal underscore in a code-like text, and _x000D_ for control characters.
String _unescape(String s) => s.replaceAllMapped(_escapedChar, (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)));

final _number = RegExp(r'^(\d+)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$');

/// [raw] as whole digits if it is a whole number (even as 1.04E+11), else as it was.
String _wholeNumber(String raw) {
  final m = _number.firstMatch(raw.trim());
  if (m == null) return raw;
  final frac = m[2] ?? '';
  final exp = (int.tryParse(m[3] ?? '0') ?? 1000) - frac.length;
  if (exp.abs() > 30) return raw;
  var digits = '${m[1]}$frac';
  if (exp >= 0) {
    digits += '0' * exp;
  } else {
    if (digits.length < -exp || digits.substring(digits.length + exp).replaceAll('0', '').isNotEmpty) return raw;
    digits = digits.substring(0, digits.length + exp);
  }
  return digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
}

int _column(String ref) {
  var n = 0;
  for (final c in ref.codeUnits.takeWhile((c) => c >= 65 && c <= 90)) {
    n = n * 26 + c - 64;
  }
  return n - 1;
}

List<List<String>> _rows(XmlDocument sheet, List<String> shared) {
  final rows = <List<String>>[];
  var next = 0; // a row without a number follows the one before
  var hidden = 0; // rows left out; later rows count from the shown ones, as the check screen lists them
  for (final row in sheet.findAllElements('row')) {
    final at = int.tryParse(row.getAttribute('r') ?? '') ?? next + 1;
    if (at < 1 || at > _maxRows) throw _damaged;
    next = at;
    if (row.getAttribute('hidden') == '1' || row.getAttribute('hidden') == 'true') {
      hidden++;
      continue;
    }
    final cells = <String>[];
    var col = 0;
    for (final c in row.findElements('c')) {
      col = c.getAttribute('r') == null ? col : _column(c.getAttribute('r')!);
      if (col < 0 || col >= _maxCols) throw _damaged;
      final v = c.getElement('v')?.innerText ?? '';
      final text = switch (c.getAttribute('t')) {
        's' => shared[int.parse(v)],
        'inlineStr' => _text(c.getElement('is')),
        'b' => v == '1' ? 'TRUE' : 'FALSE',
        'e' => '',
        'str' => v,
        _ => _wholeNumber(v),
      };
      while (cells.length <= col) {
        cells.add('');
      }
      cells[col] = _unescape(text);
      col++;
    }
    while (rows.length < at - 1 - hidden) {
      rows.add(<String>[]);
    }
    rows.add(cells);
  }
  while (rows.isNotEmpty && rows.last.every((c) => c.trim().isEmpty)) {
    rows.removeLast();
  }
  return rows;
}

/// A blank class list: the headings Student ID, Last name, First name. Built here, not from an asset.
Uint8List templateXlsx() {
  const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const pkg = 'http://schemas.openxmlformats.org/package/2006/relationships';
  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
  final cells = [
    for (final (i, h) in ['Student ID', 'Last name', 'First name'].indexed) '<c r="${'ABC'[i]}1" t="inlineStr"><is><t>$h</t></is></c>',
  ].join();
  final archive = Archive();
  void add(String name, String xml) => archive.addFile(ArchiveFile.string(name, xml));
  add(
    '[Content_Types].xml',
    '$head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>',
  );
  add('_rels/.rels', '$head<Relationships xmlns="$pkg"><Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/></Relationships>');
  add('xl/workbook.xml', '$head<workbook xmlns="$ns" xmlns:r="$rel"><sheets><sheet name="Class list" sheetId="1" r:id="rId1"/></sheets></workbook>');
  add('xl/_rels/workbook.xml.rels', '$head<Relationships xmlns="$pkg"><Relationship Id="rId1" Type="$rel/worksheet" Target="worksheets/sheet1.xml"/></Relationships>');
  add('xl/worksheets/sheet1.xml', '$head<worksheet xmlns="$ns"><sheetData><row r="1">$cells</row></sheetData></worksheet>');
  return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
}
