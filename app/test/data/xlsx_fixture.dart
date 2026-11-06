import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// A workbook as another program writes it. Each tab is (name, sheet XML, hidden?).
Uint8List fakeXlsx(List<(String, String, {bool hidden})> tabs, {String? sharedStrings, String? workbookRels, String? styles}) {
  final a = Archive();
  void add(String name, String text) => a.addFile(ArchiveFile.bytes(name, utf8.encode(text)));
  add(
    'xl/workbook.xml',
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (final (i, t) in tabs.indexed) '<sheet name="${t.$1}" sheetId="${i + 1}"${t.hidden ? ' state="hidden"' : ''} r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    workbookRels ??
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '${[for (var i = 0; i < tabs.length; i++) '<Relationship Id="rId${i + 1}" Type="x/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
            '</Relationships>',
  );
  for (final (i, t) in tabs.indexed) {
    add('xl/worksheets/sheet${i + 1}.xml', t.$2);
  }
  if (styles != null) add('xl/styles.xml', styles);
  if (sharedStrings != null) add('xl/sharedStrings.xml', sharedStrings);
  return Uint8List.fromList(ZipEncoder().encodeBytes(a));
}

/// Sheet XML from rows of cell XML (without references): `rows([['<c t="n"><v>1</v></c>']])`; a null row is left out.
String sheet(List<String> rowXml) =>
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>${rowXml.join()}</sheetData></worksheet>';

/// One-tab workbook of numbered rows; a String is an inline text cell, a num a number cell.
Uint8List simpleXlsx(List<List<Object?>> rows) => fakeXlsx([
      (
        'Sheet1',
        sheet([
          for (final (r, row) in rows.indexed)
            '<row r="${r + 1}">${[
              for (final (c, v) in row.indexed)
                if (v is num)
                  '<c r="${String.fromCharCode(65 + c)}${r + 1}"><v>$v</v></c>'
                else if (v is String)
                  '<c r="${String.fromCharCode(65 + c)}${r + 1}" t="inlineStr"><is><t>$v</t></is></c>'
            ].join()}</row>'
        ]),
        hidden: false,
      ),
    ]);
