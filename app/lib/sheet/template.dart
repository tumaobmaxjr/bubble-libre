/// Templates: the JSON description of a sheet, expanded into questions and bubble positions.
///
/// Port of engine/bubblelibre/template.py (formats 1 and 2), held to parity by
/// test/sheet/template_parity_test.dart. All coordinates are in template space: millimetres from
/// the top-left corner of the page. See GLOSSARY.md and ADR-0001 / ADR-0004.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Format 2 = format 1 + how the cut sheet is printed ("print") and whether bubbles carry letters.
const templateFormats = {1, 2};

/// Python's `repr` of a JSON value, so error messages match the engine's word for word.
// shortcut: lists and maps fall back to Dart's toString; upgrade if a message shows one.
String pyRepr(Object? v) => switch (v) {
      null => 'None',
      true => 'True',
      false => 'False',
      String s => "'$s'",
      _ => '$v',
    };

/// Each corner owns a block of 250 marker ids (ADR-0001).
const int markerBlock = 250;
/// A key sheet's Name line starts with a solid square this big (scan.py KEY_SQUARE_MM): how the engine knows it.
const double keySquareMm = 4.5;
const int maxTemplateId = markerBlock * markerBlock - 1;

class TemplateError implements Exception {
  TemplateError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Question {
  Question(this.id, this.label, this.answerType, this.readRule, this.rowLabels, this.colLabels,
      this.centers, this.required);

  final String id;
  final String label;
  final String answerType;
  final String readRule;
  final List<String> rowLabels;
  final List<String> colLabels;

  /// rows × cols bubble centres in mm.
  final List<List<Offset>> centers;
  final bool required;
}

/// A line of text printed on the sheet; [y] is its vertical centre, [size] its cap height in mm.
class SheetText {
  SheetText(this.x, this.y, this.text, [this.size = 3.0, this.align = 'left', this.header = false]);
  final double x, y;
  final String text;
  final double size;
  final String align; // left | right | center
  final bool header; // a column letter or ID digit; letters sheets print it inside the bubbles instead
}

/// A rectangle printed on the sheet, e.g. a write-in box above a code column.
class Box {
  Box(this.x, this.y, this.w, this.h);
  final double x, y, w, h;
}

class Template {
  Template._(this.id, this.name, this.widthMm, this.heightMm, this.bubbleDiameterMm,
      this.markerSizeMm, this.markerMarginMm);

  final int id;
  final String name;
  final double widthMm, heightMm, bubbleDiameterMm, markerSizeMm, markerMarginMm;
  final List<Question> questions = [];
  final List<SheetText> texts = [];
  final List<Box> boxes = [];

  /// Where the student writes their name; cropped from scans.
  Box? nameBox;

  /// Copies printed per A4 page; the page above is the cut sheet.
  int perPage = 1;

  /// Option letters / digits printed inside the bubbles.
  bool letters = false;

  /// This template with other [questions], e.g. bubble centres fitted to a photo.
  Template withQuestions(List<Question> questions) => _copy(id, questions);

  /// The same sheet under another number: another set of the quiz.
  Template withId(int id) => _copy(id, questions);

  Template _copy(int id, List<Question> questions) =>
      Template._(id, name, widthMm, heightMm, bubbleDiameterMm, markerSizeMm, markerMarginMm)
        ..questions.addAll(questions)
        ..texts.addAll(texts)
        ..boxes.addAll(boxes)
        ..nameBox = nameBox
        ..perPage = perPage
        ..letters = letters;

  /// The key sheet of this template: no Student ID block and no Name line, every other bubble where it was
  /// (scan.py `without_id`). One object per template, as the engine draws each template's blank sheet once.
  late final Template withoutStudentId = () {
    final ids = [for (final q in questions) if (q.id == 'student_id') ...q.centers.expand((r) => r)];
    final right = ids.isEmpty ? 0.0 : ids.map((c) => c.dx).reduce(math.max) + 3;
    final bottom = ids.isEmpty ? 0.0 : ids.map((c) => c.dy).reduce(math.max) + 3;
    final top = nameBox == null ? 0.0 : nameBox!.y + nameBox!.h;
    bool outside(double x, double y) => !(x <= right && top <= y && y <= bottom);
    final t = withQuestions([for (final q in questions) if (q.id != 'student_id') q])..nameBox = null;
    t.texts.removeWhere((x) => !outside(x.x, x.y));
    t.boxes.removeWhere((b) => !outside(b.x, b.y));
    return t;
  }();

  Question question(String qid) => questions.firstWhere((q) => q.id == qid,
      orElse: () => throw ArgumentError.value(qid, 'qid', 'no such question'));

  /// Corner index -> marker corners in mm, ordered TL, TR, BR, BL (ArUco order).
  Map<int, List<Offset>> markerSquaresMm() {
    final m = markerMarginMm, s = markerSizeMm, w = widthMm, h = heightMm;
    final origins = {0: Offset(m, m), 1: Offset(w - m - s, m), 2: Offset(w - m - s, h - m - s), 3: Offset(m, h - m - s)};
    return {
      for (final MapEntry(key: c, value: o) in origins.entries)
        c: [Offset(o.dx, o.dy), Offset(o.dx + s, o.dy), Offset(o.dx + s, o.dy + s), Offset(o.dx, o.dy + s)]
    };
  }

  Map<int, int> markerIds() {
    final high = id ~/ markerBlock, low = id % markerBlock;
    return {for (var c = 0; c < 4; c++) c: c * markerBlock + (c < 2 ? high : low)};
  }

  Iterable<Offset> allCenters() => questions.expand((q) => q.centers.expand((row) => row));

  /// Same template dict as the engine's `from_dict`. Throws [TemplateError].
  factory Template.fromJson(Map<String, dynamic> doc) {
    if (!templateFormats.contains(doc['format'])) {
      throw TemplateError('unsupported template format ${pyRepr(doc['format'])}, expected one of (1, 2)');
    }
    // Malformed values (wrong types) are reported as TemplateError too, never as a crash.
    try {
      return _fromJson(doc);
    } on TemplateError {
      rethrow;
    } catch (e) {
      throw TemplateError('bad template: $e');
    }
  }
}

double _f(Object? v) => v is num ? v.toDouble() : double.parse(v as String);
int _i(Object? v) => v is int ? v : (v is num ? v.toInt() : int.parse((v as String).trim()));
Object? _get(Map m, String key, [Object? fallback]) => m.containsKey(key) ? m[key] : fallback;
Object? _need(Map m, String key) => m.containsKey(key) ? m[key] : throw _Missing(key);

class _Missing implements Exception {
  _Missing(this.key);
  final String key;
}

Template _fromJson(Map<String, dynamic> doc) {
  final tid = _i(_need(doc, 'id'));
  if (tid < 0 || tid > maxTemplateId) throw TemplateError('template id must be 0..$maxTemplateId');
  final page = _get(doc, 'page', const {}) as Map;
  final bub = _get(doc, 'bubble', const {}) as Map;
  final marker = _get(doc, 'marker', const {}) as Map;
  final t = Template._(
    tid,
    _get(doc, 'name', '') as String,
    _f(_get(page, 'width_mm', 210)),
    _f(_get(page, 'height_mm', 297)),
    _f(_get(bub, 'diameter_mm', 4.5)),
    _f(_get(marker, 'size_mm', 12)),
    _f(_get(marker, 'margin_mm', 8)),
  );
  if (doc['format'] == 2) {
    final prt = doc['print'];
    if (prt is! Map || prt['paper'] != 'a4' || prt['per_page'] is! int || !const {2, 4}.contains(prt['per_page'])) {
      throw TemplateError('format 2 needs print {paper: a4, per_page: 2 or 4}, not ${pyRepr(prt)}');
    }
    final letters = _get(bub, 'letters', false);
    if (letters is! bool) throw TemplateError('bubble letters must be true or false, not ${pyRepr(letters)}');
    t.perPage = prt['per_page'] as int;
    t.letters = letters;
  }
  final pitchX = _f(_get(bub, 'pitch_x_mm', 6.5));
  final pitchY = _f(_get(bub, 'pitch_y_mm', 6.0));

  if (doc.containsKey('name_field')) {
    final nf = doc['name_field'] as Map;
    try {
      t.nameBox = Box(_f(_need(nf, 'x_mm')), _f(_need(nf, 'y_mm')), _f(_need(nf, 'w_mm')), _f(_need(nf, 'h_mm')));
    } on _Missing catch (e) {
      throw TemplateError("name field: missing field '${e.key}'");
    }
  }

  if (t.name.isNotEmpty) {
    t.texts.add(SheetText(t.widthMm / 2, t.markerMarginMm + t.markerSizeMm / 2 + 2, t.name, 4.5, 'center'));
  }
  for (final txt in (_get(doc, 'texts', const []) as List).cast<Map>()) {
    t.texts.add(SheetText(_f(txt['x_mm']), _f(txt['y_mm']), txt['text'] as String,
        _f(_get(txt, 'size_mm', 3.0)), _get(txt, 'align', 'left') as String));
  }

  final blocks = (_get(doc, 'blocks', const []) as List).cast<Map>();
  for (var i = 0; i < blocks.length; i++) {
    try {
      _expandBlock(t, blocks[i], pitchX, pitchY);
    } on _Missing catch (e) {
      throw TemplateError("block $i (${blocks[i]['type']}): missing field '${e.key}'");
    }
  }
  _validate(t);
  return t;
}

List<List<Offset>> _grid(double x0, double y0, int rows, int cols, double px, double py) => [
      for (var r = 0; r < rows; r++) [for (var c = 0; c < cols; c++) Offset(x0 + px * c, y0 + py * r)]
    ];

List<String> _chars(String s) => [for (final r in s.runes) String.fromCharCode(r)];

void _expandBlock(Template t, Map b, double pitchX, double pitchY) {
  final kind = _need(b, 'type');
  final x0 = _f(_need(b, 'x_mm')), y0 = _f(_need(b, 'y_mm'));
  final px = _f(_get(b, 'pitch_x_mm', pitchX));
  final py = _f(_get(b, 'pitch_y_mm', pitchY));
  final required = _get(b, 'required', false) == true;
  final labelGap = px * 0.75;

  void columnHeaders(List<String> cols) {
    for (var c = 0; c < cols.length; c++) {
      t.texts.add(SheetText(x0 + c * px, y0 - py * 0.85, cols[c], 2.6, 'center', true));
    }
  }

  void rowLabels(List<String> rows, double size, [bool header = false]) {
    for (var r = 0; r < rows.length; r++) {
      t.texts.add(SheetText(x0 - labelGap, y0 + r * py, rows[r], size, 'right', header));
    }
  }

  void labelLine() {
    final label = b['label'];
    if (label is String && label.isNotEmpty) t.texts.add(SheetText(x0, y0 - py * 1.8, label, 3.0, 'left'));
  }

  switch (kind) {
    case 'options' || 'true_false' || 'multi_select' || 'ordinal_scale':
      final List<String> cols;
      if (kind == 'true_false') {
        cols = [for (final l in _get(b, 'labels', const ['T', 'F']) as List) '$l'];
      } else if (kind == 'ordinal_scale') {
        final lo = _i(_need(b, 'min')), hi = _i(_need(b, 'max'));
        cols = [for (var v = lo; v <= hi; v++) '$v'];
      } else {
        final labels = b['labels'] as List?;
        cols = labels != null && labels.isNotEmpty
            ? [for (final l in labels) '$l']
            : _chars('ABCDEFGHIJKLMNOPQRSTUVWXYZ').take(_i(_need(b, 'options'))).toList();
      }
      final rule = kind == 'multi_select' ? 'multi' : 'single';
      final first = _i(_need(b, 'first')), count = _i(_need(b, 'count'));
      final title = b['title'];
      if (title is String && title.isNotEmpty) {
        t.texts.add(SheetText(x0 - labelGap, y0 - 2 * py, title, 3.0, 'left'));
      }
      columnHeaders(cols);
      for (var r = 0; r < count; r++) {
        final n = first + r;
        final centers = _grid(x0, y0 + r * py, 1, cols.length, px, py);
        t.questions.add(Question('q$n', '$n', kind as String, rule, ['$n'], cols, centers, required));
        t.texts.add(SheetText(x0 - labelGap, y0 + r * py, '$n', 2.8, 'right'));
      }

    case 'numerical' || 'code':
      final digits = _i(_need(b, 'digits'));
      final alphabet = _chars(_get(b, 'alphabet', '0123456789') as String);
      final qid = _need(b, 'id') as String;
      final label = _get(b, 'label', qid) as String;
      final centers = _grid(x0, y0, alphabet.length, digits, px, py);
      t.questions.add(Question(qid, label, kind as String, 'digit_columns', alphabet,
          [for (var i = 0; i < digits; i++) '${i + 1}'], centers, required));
      // write-in boxes above each column, row labels on the left
      for (var c = 0; c < digits; c++) {
        t.boxes.add(Box(x0 + c * px - px / 2 + 0.4, y0 - py * 1.9, px - 0.8, py * 1.2));
      }
      rowLabels(alphabet, 2.6, true);
      t.texts.add(SheetText(x0 - px / 2, y0 - py * 2.6, label, 3.0, 'left'));

    case 'matrix':
      final rows = [for (final r in _need(b, 'rows') as List) '$r'];
      final cols = [for (final c in _need(b, 'columns') as List) '$c'];
      final qid = _need(b, 'id') as String;
      t.questions.add(Question(qid, _get(b, 'label', qid) as String, 'matrix', 'single', rows, cols,
          _grid(x0, y0, rows.length, cols.length, px, py), required));
      columnHeaders(cols);
      rowLabels(rows, 2.8);
      labelLine();

    case 'ranking':
      final items = [for (final i in _need(b, 'items') as List) '$i'];
      final cols = [for (var i = 0; i < items.length; i++) '${i + 1}'];
      final qid = _need(b, 'id') as String;
      t.questions.add(Question(qid, _get(b, 'label', qid) as String, 'ranking', 'ranking', items, cols,
          _grid(x0, y0, items.length, cols.length, px, py), required));
      columnHeaders(cols);
      rowLabels(items, 2.8);
      labelLine();

    default:
      throw TemplateError('unknown block type $kind');
  }
}

String _mm(Offset p) => '(${p.dx.toStringAsFixed(1)}, ${p.dy.toStringAsFixed(1)})';

void _validate(Template t) {
  final seen = <String>{}, dupes = <String>{};
  for (final q in t.questions) {
    if (!seen.add(q.id)) dupes.add(q.id);
  }
  if (dupes.isNotEmpty) throw TemplateError('duplicate question ids: ${dupes.toList()..sort()}');
  if (t.questions.isEmpty) return;

  final pts = t.allCenters().toList();
  final r = t.bubbleDiameterMm / 2;
  // inside the page and clear of the markers
  final keepOut = t.markerMarginMm + t.markerSizeMm + r + 1.0;
  for (final p in pts) {
    final (x, y) = (p.dx, p.dy);
    if (!(r < x && x < t.widthMm - r && r < y && y < t.heightMm - r)) {
      throw TemplateError('bubble at ${_mm(p)} mm is off the page');
    }
    final nearX = x < keepOut || x > t.widthMm - keepOut;
    final nearY = y < keepOut || y > t.heightMm - keepOut;
    if (nearX && nearY) throw TemplateError('bubble at ${_mm(p)} mm is too close to a marker');
  }
  final b = t.nameBox;
  if (b != null) {
    for (final p in pts) {
      if (b.x - r < p.dx && p.dx < b.x + b.w + r && b.y - r < p.dy && p.dy < b.y + b.h + r) {
        throw TemplateError('bubble at ${_mm(p)} mm is inside the name field');
      }
    }
  }
  // no overlapping bubbles (also catches blocks placed on top of each other)
  var best = double.infinity;
  var at = pts.first;
  for (var i = 0; i < pts.length; i++) {
    for (var j = i + 1; j < pts.length; j++) {
      final dx = pts[i].dx - pts[j].dx, dy = pts[i].dy - pts[j].dy;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < best) (best, at) = (d, pts[i]);
    }
  }
  if (best < t.bubbleDiameterMm + 0.8) throw TemplateError('bubbles overlap or touch near ${_mm(at)} mm');
}
