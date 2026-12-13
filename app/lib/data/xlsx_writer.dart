/// A small xlsx writer, shared by the backup file and the gradebook.
library;

import 'dart:convert';

const _ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _pkgRels = 'http://schemas.openxmlformats.org/package/2006/relationships';
const _docRels = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _xmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December',
];

String monthName(int month) => _months[month - 1];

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

/// Styles by index, for an [XCell]: yellow To check, red percent, Missed counted as 0, grey word that shrinks to fit
/// (each plain, banded), wrapping right-aligned heading, right-aligned text, right-aligned yellow.
const xHeading = 1, xLabel = 4, xPercent = 5, xBandedPercent = 6, xCell = 7, xBanded = 3, xRed = 8, xBandedRed = 9;
const xYellow = 13, xRedPercent = 14, xBandedRedPercent = 15, xMissedZero = 16, xBandedMissedZero = 17;
const xGreyWord = 18, xBandedGreyWord = 19, xHeadWrap = 20, xRight = 21, xYellowRight = 22;

/// Styles by index, in styles.xml: 1 heading, 2 title, 3 banded row, 4 label, 5 percent, 6 banded percent, 7 table cell,
/// 8 and 9 red bold (plain, banded), 10 and 11 grey (plain, banded), 12 right-aligned heading, then the [XCell] ones above. Table cells have a thin grey border.
const _styles = '$_xmlHead<styleSheet xmlns="$_ns">'
    '<numFmts count="2"><numFmt numFmtId="164" formatCode="0&quot;%&quot;"/><numFmt numFmtId="165" formatCode="0;-0;&quot;0 · Missed&quot;"/></numFmts>'
    '<fonts count="6"><font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
    '<font><b/><sz val="20"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFB3261E"/><name val="Calibri"/></font><font><sz val="11"/><color rgb="FF5A5F65"/><name val="Calibri"/></font></fonts>'
    '<fills count="5"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF1B1E21"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFF2F3F0"/></patternFill></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFFFE14D"/></patternFill></fill></fills>'
    '<borders count="3"><border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left style="thin"><color rgb="FFC9CCD0"/></left><right style="thin"><color rgb="FFC9CCD0"/></right><top style="thin"><color rgb="FFC9CCD0"/></top><bottom style="thin"><color rgb="FFC9CCD0"/></bottom><diagonal/></border>'
    '<border><left style="thin"><color rgb="FF1B1E21"/></left><right style="thin"><color rgb="FF1B1E21"/></right><top style="thin"><color rgb="FF1B1E21"/></top><bottom style="thin"><color rgb="FF1B1E21"/></bottom><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="23"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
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
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right"/></xf>'
    '<xf numFmtId="0" fontId="3" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="164" fontId="4" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>'
    '<xf numFmtId="164" fontId="4" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="165" fontId="4" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1"/>'
    '<xf numFmtId="165" fontId="4" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>'
    '<xf numFmtId="0" fontId="5" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment shrinkToFit="1"/></xf>'
    '<xf numFmtId="0" fontId="5" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment shrinkToFit="1"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" wrapText="1"/></xf>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment horizontal="right"/></xf>'
    '<xf numFmtId="0" fontId="3" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right"/></xf></cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

/// A tab: the rows, the index of its heading row, if it has one (the rows above it are the title block), the
/// column shown with a % sign, if any, and how many columns stay put when scrolling across. [widths] (characters)
/// replace the measured ones; [headHeight] and [topHeight] (the rows between the title and the heading) are in points.
/// [textColumn] holds numbers kept as text, which Excel is told not to warn about.
class XlsxTab {
  XlsxTab(this.rows, {this.head, this.percent, this.freezeCols = 0, this.widths, this.headHeight, this.topHeight, this.textColumn, this.locked = false, this.note});
  final List<List<Object?>> rows;
  final int? head, percent, textColumn;
  final int freezeCols;
  /// No password: guards against accidents. Cells can still be selected and copied.
  final bool locked;
  /// A first row of its own above everything else; the rest sits one row lower.
  final String? note;
  final List<double>? widths;
  final double? headHeight, topHeight;
}

/// A cell whose style the caller chooses: no guessing from its value, no banding.
class XCell {
  const XCell(this.value, this.style);
  final Object? value;
  final int style;
}

Object? _valueOf(Object? cell) => cell is XCell ? cell.value : cell;

/// 30.0 is written 30.
num _num(num v) => v == v.roundToDouble() ? v.round() : v;

/// 0 is A, 25 is Z, 26 is AA.
String columnName(int index) => (index < 26 ? '' : columnName(index ~/ 26 - 1)) + String.fromCharCode(65 + index % 26);

/// A String is always written as text, so an ID keeps its zeros and a leading = never runs. Null leaves the cell empty.
String sheetXml(XlsxTab tab) {
  final head = tab.head;
  final widths = <int>[];
  for (final row in tab.rows.skip(head ?? tab.rows.length)) {
    for (final (c, v) in row.map(_valueOf).indexed) {
      if (widths.length <= c) widths.add(0);
      if (v != null && '$v'.length > widths[c]) widths[c] = '$v'.length;
    }
  }
  final o = tab.note == null ? 0 : 1;
  final out = StringBuffer('$_xmlHead<worksheet xmlns="$_ns">');
  if (head != null) {
    final cols = tab.freezeCols;
    out.write('<sheetViews><sheetView workbookViewId="0"><pane ${cols > 0 ? 'xSplit="$cols" ' : ''}ySplit="${head + 1 + o}" topLeftCell="${columnName(cols)}${head + 2 + o}" activePane="${cols > 0 ? 'bottomRight' : 'bottomLeft'}" state="frozen"/></sheetView></sheetViews>');
  }
  if (head != null) out.write('<sheetFormatPr defaultRowHeight="22.5" customHeight="1"/>');
  final Iterable<num> columnWidths = tab.widths ?? (head == null ? const [100] : widths.map((w) => (w + 3).clamp(10, 50)));
  // shortcut: width is the longest cell, capped, not measured text; upgrade if Excel clips real names.
  out.write('<cols>${[
    for (final (c, w) in columnWidths.indexed)
      '<col min="${c + 1}" max="${c + 1}" width="${_num(w)}" customWidth="1"/>'
  ].join()}</cols><sheetData>');
  // columns of numbers get right-aligned headings
  final numeric = {
    for (final row in tab.rows.skip((head ?? tab.rows.length) + 1))
      for (final (c, v) in row.map(_valueOf).indexed)
        if (v is num) c
  };
  if (tab.note case final note?) out.write('<row r="1"><c r="A1" s="$xLabel" t="inlineStr"><is><t xml:space="preserve">${_cellText(note)}</t></is></c></row>');
  for (final (r, row) in tab.rows.indexed) {
    // style: title, label cells of the info line, heading, then every other data row banded
    final style = r == 0 ? 2 : r == head ? 1 : head != null && r > head && (r - head).isEven ? 3 : 0;
    final points = r == head ? tab.headHeight : head != null && r > 0 && r < head ? tab.topHeight : null;
    final height = points == null ? '' : ' ht="${_num(points)}" customHeight="1"';
    out.write('<row r="${r + 1 + o}"$height>');
    for (final (c, cell) in row.indexed) {
      final value = _valueOf(cell);
      final at = '${columnName(c)}${r + 1 + o}';
      final banded = style == 3;
      final inTable = head != null && r > head;
      // the Result words that stand out: red bold, or grey
      final word = inTable && value is String ? (value.startsWith('Below pass mark') ? 8 : value.startsWith('Not scanned') || value.startsWith('Not on the list') ? 10 : 0) : 0;
      final look = cell is XCell ? cell.style
          : r >= 1 && r <= 3 && c == 0 ? 4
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
  out.write('</sheetData>');
  if (tab.locked) out.write('<sheetProtection sheet="1" objects="1" scenarios="1"/>'); // right after sheetData, before ignoredErrors
  if (tab.textColumn case final c?) {
    out.write('<ignoredErrors><ignoredError sqref="${columnName(c)}1:${columnName(c)}1048576" numberStoredAsText="1"/></ignoredErrors>');
  }
  out.write('</worksheet>');
  return out.toString();
}

/// The parts of a workbook with one worksheet per tab, by tab name. [extraTypes] and [extraRootRels] declare a part
/// the caller adds to the zip.
Map<String, String> workbookParts(Map<String, XlsxTab> tabs, {bool readOnly = false, String extraTypes = '', String extraRootRels = ''}) {
  final names = tabs.keys.toList();
  String path(int i) => 'worksheets/sheet${i + 1}.xml';
  return {
    '[Content_Types].xml': '$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '${[for (var i = 0; i < names.length; i++) '<Override PartName="/xl/${path(i)}" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '$extraTypes'
        '</Types>',
    '_rels/.rels': '$_xmlHead<Relationships xmlns="$_pkgRels">'
        '<Relationship Id="rId1" Type="$_docRels/officeDocument" Target="xl/workbook.xml"/>'
        '$extraRootRels'
        '</Relationships>',
    'xl/workbook.xml': '$_xmlHead<workbook xmlns="$_ns" xmlns:r="$_docRels">${readOnly ? '<fileSharing readOnlyRecommended="1"/>' : ''}<sheets>'
        '${[for (final (i, name) in names.indexed) '<sheet name="${const HtmlEscape(HtmlEscapeMode.attribute).convert(name.replaceAll(_notXml, ''))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '$_xmlHead<Relationships xmlns="$_pkgRels">'
        '${[for (var i = 0; i < names.length; i++) '<Relationship Id="rId${i + 1}" Type="$_docRels/worksheet" Target="${path(i)}"/>'].join()}'
        '<Relationship Id="rId${names.length + 1}" Type="$_docRels/styles" Target="styles.xml"/>'
        '</Relationships>',
    'xl/styles.xml': _styles,
    for (final (i, name) in names.indexed) 'xl/${path(i)}': sheetXml(tabs[name]!),
  };
}
