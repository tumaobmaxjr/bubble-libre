/// Automatic layout: turn a quiz spec (a list of sections) into a template dict.
///
/// Port of engine/bubblelibre/layout.py, held to parity by test/sheet/layout_parity_test.dart.
/// Questions are numbered 1, 2, 3… in section order and flow into columns, left to right.
library;

import 'dart:math' as math;

import 'template.dart';
import 'text_widths.dart';

const papers = {'a4': (210.0, 297.0), 'letter': (215.9, 279.4)};
const bubbleD = 4.5, pitchX = 6.5, pitchY = 6.0;
const markerSize = 12.0, markerMargin = 8.0;

/// The most Student ID digits a sheet has room for.
const maxIdDigits = 12;
const idX = 30.0, idY = 56.0;
const yTop = idY + 9 * pitchY + 14; // 124: top of the question area
const _left = 20.0, rightMargin = 20.0, bottomMargin = 24.0;
const columnGap = 8.0;
// Half page (2 per A4): the cut sheet, and its question area beside the ID block (titles at y 55,
// first row y 67). Full-page sheets keep the constants above and stay format 1.
const halfPage = (210.0, 148.5);
const halfYTop = 52.0;

/// Letters inside the bubbles on multi-up sheets; set once by the letters A/B (spec), same as the
/// engine's LETTERS_IN_BUBBLES. A spec's "letters" overrides it (the photo kit prints both variants).
const lettersInBubbles = false;
const labelGap = pitchX * 0.75; // template.dart puts row labels this far left of the first bubble
const splittable = {'options', 'true_false', 'multi_select', 'ordinal_scale'};
const titles = {'options': 'Choose one', 'true_false': 'True / False', 'multi_select': 'Select all that apply'};

/// The quiz spec cannot be laid out on one page.
class LayoutError extends TemplateError {
  LayoutError(super.message);
}

class _SpecError implements Exception {
  _SpecError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Printed width of a text: the sum of its characters' widths from the engine's fixed table.
/// A character missing from the table counts as the widest one, so it can only widen a column.
double textMm(String text, double sizeMm) {
  final widths = textWidths['$sizeMm']!;
  final widest = widths.values.reduce(math.max);
  // Python's sum() of floats (3.12+): Neumaier-compensated, so a column lands on the engine's 0.01 mm
  var sum = 0.0, c = 0.0;
  for (final r in text.runes) {
    final x = widths[String.fromCharCode(r)] ?? widest;
    final t = sum + x;
    c += sum.abs() >= x.abs() ? (sum - t) + x : (x - t) + sum;
    sum = t;
  }
  return c != 0 && c.isFinite ? sum + c : sum;
}

/// Python's `round(x, 2)`: correctly rounded, exact ties to even.
double _round2(double x) {
  final t = x * 100;
  // An exact tie needs x to be a multiple of 1/8 (x * 8 is exact, being a power of two).
  if (t - t.floorToDouble() == 0.5 && (x * 8) == (x * 8).roundToDouble()) {
    final lo = t.floor();
    return (lo.isEven ? lo : lo + 1) / 100;
  }
  return double.parse(x.toStringAsFixed(2));
}

/// Python's float `a // b` for b > 0.
double _floorDiv(double a, double b) {
  var mod = a.remainder(b);
  var div = (a - mod) / b;
  if (mod != 0 && (mod < 0)) {
    mod += b;
    div -= 1.0;
  }
  if (div == 0) return 0.0;
  var floordiv = div.floorToDouble();
  if (div - floordiv > 0.5) floordiv += 1.0;
  return floordiv;
}

/// Python's `int(v)` for the values a JSON spec can hold.
int _int(Object? v) {
  if (v is int) return v;
  if (v is double) {
    if (!v.isFinite) throw _SpecError('cannot convert $v to an integer');
    return v.toInt();
  }
  if (v is String) {
    final n = int.tryParse(v.trim());
    if (n != null) return n;
    throw _SpecError("invalid literal for int(): '$v'");
  }
  throw _SpecError('expected a whole number, not $v');
}

Object? _need(Map sec, String key) => sec.containsKey(key) ? sec[key] : throw _SpecError("missing '$key'");

List<String> _strs(Object? v) {
  if (v is String) return [for (final r in v.runes) String.fromCharCode(r)];
  if (v is List) return [for (final x in v) '$x'];
  throw _SpecError('expected a list, not $v');
}

/// Block dict without position, its row labels, column labels, above-height and title offset.
(Map<String, dynamic>, List<String>, List<String>, double, double) _sectionBlock(Map sec, int first) {
  final kind = _need(sec, 'type');
  if (splittable.contains(kind)) {
    final count = _int(_need(sec, 'count'));
    if (count < 1) throw _SpecError('count must be at least 1');
    final Map<String, dynamic> block;
    final List<String> cols;
    final String title;
    if (kind == 'true_false') {
      (block, cols) = ({'type': kind}, ['T', 'F']);
      title = titles[kind]!;
    } else if (kind == 'ordinal_scale') {
      final lo = _int(_need(sec, 'min')), hi = _int(_need(sec, 'max'));
      if (hi <= lo) throw _SpecError('max must be greater than min');
      (block, cols) = ({'type': kind, 'min': lo, 'max': hi}, [for (var v = lo; v <= hi; v++) '$v']);
      title = 'Rate $lo to $hi';
    } else {
      final n = _int(_need(sec, 'options'));
      if (n < 2 || n > 26) throw _SpecError('options must be 2..26');
      (block, cols) = ({'type': kind, 'options': n}, [for (var c = 0; c < n; c++) String.fromCharCode(65 + c)]);
      title = titles[kind]!;
    }
    final rows = [for (var r = 0; r < count; r++) '${first + r}'];
    return ({...block, 'title': title}, rows, cols, 2.5 * pitchY, -labelGap);
  }
  final qid = 'q$first', label = '$first.';
  switch (kind) {
    case 'numerical':
      final digits = _int(_need(sec, 'digits'));
      if (digits < 1) throw _SpecError('digits must be at least 1');
      return (
        {'type': kind, 'id': qid, 'label': label, 'digits': digits},
        _strs('0123456789'),
        [for (var i = 0; i < digits; i++) '${i + 1}'],
        2.6 * pitchY,
        -pitchX / 2,
      );
    case 'matrix':
      final rows = _strs(_need(sec, 'rows')), cols = _strs(_need(sec, 'columns'));
      if (rows.isEmpty || cols.isEmpty) throw _SpecError('rows and columns must not be empty');
      return ({'type': kind, 'id': qid, 'label': label, 'rows': rows, 'columns': cols}, rows, cols, 2.6 * pitchY, 0.0);
    case 'ranking':
      final items = _strs(_need(sec, 'items'));
      if (items.length < 2) throw _SpecError('ranking needs at least 2 items');
      return (
        {'type': kind, 'id': qid, 'label': label, 'items': items},
        items,
        [for (var i = 0; i < items.length; i++) '${i + 1}'],
        2.6 * pitchY,
        0.0,
      );
  }
  throw _SpecError('unknown section type');
}

Object? _get(Map m, String key, Object? fallback) => m.containsKey(key) ? m[key] : fallback;

/// Quiz spec -> template dict (format 1, or 2 for per_page 2). Throws [LayoutError] if it does not fit.
///
/// A full page is laid out as before first, so every sheet that fitted keeps its exact template; only a quiz that
/// does not fit is laid out again with columns beside the ID block (spec 2026-12-06-sheet-100).
Map<String, dynamic> layoutSheet(Map<String, dynamic> spec) {
  try {
    return _layout(spec, beside: false);
  } on LayoutError {
    if (_get(spec, 'per_page', 1) != 1) rethrow;
    return _layout(spec, beside: true);
  }
}

Map<String, dynamic> _layout(Map<String, dynamic> spec, {required bool beside}) {
  final tid = spec['id'];
  if (!(tid is int && tid >= 0 && tid <= maxTemplateId)) {
    throw LayoutError('id must be a whole number 0..$maxTemplateId, not ${pyRepr(tid)}');
  }
  final paper = _get(spec, 'paper', 'a4');
  if (!papers.containsKey(paper)) {
    throw LayoutError("paper must be one of ['a4', 'letter'], not ${pyRepr(paper)}");
  }
  final digits = _get(spec, 'student_id_digits', 6);
  if (!(digits is int && digits >= 4 && digits <= maxIdDigits)) {
    throw LayoutError('student_id_digits must be 4..$maxIdDigits, not ${pyRepr(digits)}');
  }
  final perPage = _get(spec, 'per_page', 1);
  if (perPage is! int || !const {1, 2, 4}.contains(perPage)) {
    throw LayoutError('per_page must be 1, 2 or 4, not ${pyRepr(perPage)}');
  }
  if (perPage == 4) throw LayoutError('4 per page is not available yet');
  // format 1 cannot store it; a kit's A and B would print the same
  if (perPage == 1 && spec.containsKey('letters')) throw LayoutError('letters are only on 2 or 4 per page');
  final besideX = idX + (digits - 1) * pitchX + bubbleD / 2 + columnGap;
  final double width, height, colTop, left;
  if (perPage == 1) {
    ((width, height), colTop, left) = (papers[paper]!, yTop, _left);
  } else if (paper != 'a4') {
    throw LayoutError('$perPage per page is only on A4 paper');
  } else {
    // columns start beside the ID block, a column gap right of its bubbles
    ((width, height), colTop) = (halfPage, halfYTop);
    left = besideX;
  }

  // a column clear of the ID block starts beside it, as on the half page
  double top(double x) => beside && x >= besideX ? halfYTop : colTop;

  final blocks = <Map<String, dynamic>>[
    {'type': 'code', 'id': 'student_id', 'label': 'Student ID', 'digits': digits, 'x_mm': idX, 'y_mm': idY, 'required': true}
  ];
  final right = width - rightMargin, bottom = height - bottomMargin - bubbleD / 2; // lowest bubble centre
  var (colX, colW, y) = (left, 0.0, top(left));
  var number = 1;

  final sections = _get(spec, 'sections', const []) as List;
  for (var i = 0; i < sections.length; i++) {
    final sec = sections[i];
    final kind = sec is Map ? sec['type'] : null;
    final where = 'section $i ($kind)';
    final Map<String, dynamic> block;
    final List<String> rows, cols;
    final double above, titleDx;
    try {
      if (sec is! Map) throw _SpecError('a section must be an object');
      (block, rows, cols, above, titleDx) = _sectionBlock(sec, number);
    } on _SpecError catch (e) {
      throw LayoutError('$where: $e');
    }
    final splits = splittable.contains(kind);
    // room for row labels: 9 mm for question numbers, 1.8 mm per character for matrix/ranking
    // labels. Printed text may reach at most half a column gap past its column, so it can never
    // land on a bubble of the neighbouring column (a printed stroke there could read as a mark).
    final rule = splits || kind == 'numerical' ? 9.0 : 1.8 * rows.map((r) => r.runes.length).reduce(math.max) + 3;
    final labelW = math.max(rule, rows.map((r) => textMm(r, 2.8)).reduce(math.max) + labelGap - columnGap / 2);
    final gridW = labelW + (cols.length - 1) * pitchX + bubbleD / 2;
    final title = (block['title'] as String?) ?? (block['label'] as String? ?? '');
    final widthFirst = math.max(gridW, labelW + titleDx + textMm(title, 3.0) - columnGap / 2);

    var todo = splits ? rows.length : 1;
    var firstChunk = true;
    while (todo > 0) {
      final w = firstChunk ? widthFirst : gridW;
      final y0 = y + above;
      var fit = y0 <= bottom ? _floorDiv(bottom - y0, pitchY).toInt() + 1 : 0;
      if (splits) {
        fit = math.min(fit, todo);
      } else if (fit < rows.length) {
        fit = 0; // numerical, matrix and ranking never split
      }
      if (fit == 0 || colX + w > right) {
        if (y == top(colX)) throw LayoutError('$where does not fit on one page'); // an empty column
        (colX, colW) = (colX + colW + columnGap, 0.0);
        y = top(colX);
        continue;
      }
      final b = <String, dynamic>{...block, 'x_mm': _round2(colX + labelW), 'y_mm': _round2(y0)};
      if (splits) {
        b['first'] = number;
        b['count'] = fit;
        if (!firstChunk) b.remove('title');
        number += fit;
        todo -= fit;
        y = y0 + fit * pitchY;
      } else {
        number += 1;
        todo = 0;
        y = y0 + rows.length * pitchY;
      }
      blocks.add(b);
      colW = math.max(colW, w);
      firstChunk = false;
    }
  }

  final doc = <String, dynamic>{
    'format': perPage == 1 ? 1 : 2,
    'id': tid,
    'name': _get(spec, 'name', ''),
    'page': {'width_mm': width, 'height_mm': height},
    'bubble': <String, Object>{'diameter_mm': bubbleD, 'pitch_x_mm': pitchX, 'pitch_y_mm': pitchY},
    'marker': {'size_mm': markerSize, 'margin_mm': markerMargin},
    'name_field': {'x_mm': 20, 'y_mm': 26, 'w_mm': width - 40, 'h_mm': 10},
    'blocks': blocks,
  };
  if (perPage > 1) {
    final letters = _get(spec, 'letters', lettersInBubbles);
    if (letters is! bool) throw LayoutError('letters must be true or false, not ${pyRepr(letters)}');
    doc['print'] = {'paper': 'a4', 'per_page': perPage};
    (doc['bubble'] as Map)['letters'] = letters;
  }
  Template.fromJson(doc); // self-check: a layout bug must never produce an overlapping or off-page sheet
  return doc;
}
