import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bubblelibre/data/read_xlsx.dart';
import 'package:bubblelibre/data/xlsx_writer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'openpyxl.dart';

Uint8List zipped(Map<String, String> parts) {
  final archive = Archive();
  parts.forEach((name, xml) => archive.addFile(ArchiveFile.string(name, xml)));
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  test('columnName', () {
    expect([0, 25, 26, 51, 701, 702].map(columnName), ['A', 'Z', 'AA', 'AZ', 'ZZ', 'AAA']);
  });

  test('30 columns round-trip', () {
    final row = [for (var i = 0; i < 30; i++) 'c$i'];
    final parts = workbookParts({'Wide': XlsxTab([row])});
    expect(readXlsx(zipped(parts))['Wide'], [row]);
    expect(parts['xl/worksheets/sheet1.xml'], contains('r="AD1"'));
  });

  test('XCell keeps its style', () {
    final xml = sheetXml(XlsxTab([const [XCell(0, xMissedZero), XCell(null, xYellow)]]));
    expect(xml, contains('<c r="A1" s="16"><v>0</v></c>'));
    expect(xml, contains('<c r="B1" s="13"/>'));
  });

  test('frozen columns', () {
    final xml = sheetXml(XlsxTab([['t'], ['i'], ['h'], ['d']], head: 2, freezeCols: 3));
    expect(xml, contains('xSplit="3"'));
    expect(xml, contains('ySplit="3"'));
    expect(xml, contains('topLeftCell="D4"'));
  });

  test('widths and header height', () {
    final xml = sheetXml(XlsxTab([['a', 'b']], head: 0, widths: [15, 12], headHeight: 30));
    expect(xml, contains('<col min="1" max="1" width="15" customWidth="1"/>'));
    expect(xml, contains('<col min="2" max="2" width="12" customWidth="1"/>'));
    expect(xml, contains('<row r="1" ht="30" customHeight="1">'));
  });

  test('tab name escaped', () {
    final parts = workbookParts({'A & <B> "C"': XlsxTab([['x']])});
    expect(parts['xl/workbook.xml'], contains('name="A &amp; &lt;B&gt; &quot;C&quot;"'));
  });

  test('readOnly only when asked', () {
    final tabs = {'A': XlsxTab([['x']])};
    expect(workbookParts(tabs)['xl/workbook.xml'], isNot(contains('fileSharing')));
    expect(workbookParts(tabs, readOnly: true)['xl/workbook.xml'], contains('fileSharing'));
  });

  test('every style index exists in styles.xml', () {
    final styles = workbookParts({'A': XlsxTab([['x']])})['xl/styles.xml']!;
    final xfs = RegExp(r'<cellXfs count="(\d+)">(.*)</cellXfs>').firstMatch(styles)!;
    expect(int.parse(xfs[1]!), xYellowRight + 1);
    expect(RegExp('<xf ').allMatches(xfs[2]!).length, xYellowRight + 1);
    expect(styles, contains('</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'));
  });

  test('smaller rows above the heading, and a text column Excel does not warn about, only when asked', () {
    final rows = [['title'], ['info'], ['head'], ['data']];
    final plain = sheetXml(XlsxTab(rows, head: 2));
    expect(plain, allOf(isNot(contains('ht="15"')), isNot(contains('ignoredErrors'))));
    final xml = sheetXml(XlsxTab(rows, head: 2, topHeight: 15, textColumn: 2));
    expect(RegExp(r'<row r="(\d+)" ht="15" customHeight="1">').allMatches(xml).map((m) => m[1]), ['2']);
    expect(xml, endsWith('</sheetData><ignoredErrors><ignoredError sqref="C1:C1048576" numberStoredAsText="1"/></ignoredErrors></worksheet>'));
  });

  test('opens in openpyxl', () async {
    final dir = Directory.systemTemp.createTempSync('xlsx_writer');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cells = [for (var s = 0; s <= xYellowRight; s++) XCell(s, s)];
    final file = File('${dir.path}/w.xlsx')
      ..writeAsBytesSync(zipped(workbookParts({
        'Wide': XlsxTab([[...cells, for (var i = cells.length; i < 30; i++) 'c$i']], head: 0, freezeCols: 3, headHeight: 30)
      })));
    final seen = await openpyxl(file.path, r'''
ws = wb["Wide"]
print(json.dumps({"cols": ws.max_column, "frozen": ws.freeze_panes,
  "formats": [ws.cell(1, i + 1).number_format for i in (14, 16)],
  "fill": ws.cell(1, 14).fill.fgColor.rgb, "shrink": ws.cell(1, 19).alignment.shrink_to_fit}))
''');
    expect(jsonDecode(seen), {'cols': 30, 'frozen': 'D2', 'formats': ['0"%"', '0;-0;"0 · Missed"'], 'fill': 'FFFFE14D', 'shrink': true});
  }, skip: skipOpenpyxl);
}
