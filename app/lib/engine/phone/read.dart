/// Read logic of the phone engine: thresholds, read rules and retake rules.
///
/// Line-by-line port of the same-named functions in engine/bubblelibre/scan.py, held to it by
/// test/engine/read_parity_test.dart. Constants are copied from scan.py; change them there first
/// (ADR-0002).
library;

import 'dart:math' as math;

import '../../sheet/template.dart';
import '../engine.dart';

const double pxPerMm = 8.0;
const double maxFlaggedFraction = 0.4;
const int minRetakeFlags = 5;
const photoReasons = {'ambiguous', 'low_contrast'};
const double lowContrast = 0.4;
const double maxBoost = 2.5;
const int clipLevels = 3;
const int overshoot = 6;
const double maxClipped = 0.2;
const double whiteMargin = 0.9;
const double blackInk = 40;
const double midTone = 180; // outlines' median ring grey above this: an exposure gain, not a white sheet
const double washedInk = 0.65; // printed black lighter than this (photocopy, overexposure): a blank can't be trusted
const double circledShare = 0.2; // scan.py CIRCLED: a ring this share of the empty-to-mark gap darker is a circle
const double circledOutShare = 0.25; // scan.py CIRCLED_OUT: the same for the band outside the outline
const double strokeShare = 0.55; // scan.py STROKE: a quarter of the inside under this share of the ink: lines
const double tickShare = 0.35; // scan.py TICK: the inside's lightest sector under this share of its darkest
const double middleShare = 0.25; // scan.py MIDDLE: the middle disc, in radii; an X crosses there
const double middleInk = 0.5; // scan.py MIDDLE_INK: a lighter middle this share of `low`: pencil shine, not paper
const double blockShare = 0.5; // scan.py BLOCK_SHARE: own thresholds only with marks in this share of the rows
const double blockGap = 0.08; // scan.py BLOCK_GAP: ... marks at least this much darker than the empties
const double blockSigmas = 10; // scan.py BLOCK_SIGMAS: ... and that gap this many times the empties' spread

class Thresholds {
  Thresholds({required this.empty, required this.filled, required this.ghost, required this.low, required this.high});

  /// Typical fill score of an empty bubble / of a mark on this sheet.
  final double empty, filled;

  /// Above [ghost] an "empty" bubble still shows a trace; below [low] empty; at or above [high] a mark.
  final double ghost, low, high;
}

/// The read left (part of) the answer empty.
bool isBlank(Object? value) => value == null || value == '' || (value is List && (value.isEmpty || value.contains(null)));

bool needsRetake(List<Flag> flags, int nQuestions) {
  final n = {for (final f in flags) if (photoReasons.contains(f.reason)) f.questionId}.length;
  return n >= minRetakeFlags && n > maxFlaggedFraction * nQuestions;
}

/// A bubble that scores as a mark while a quarter of its inside is still paper, or far lighter than its own ink
/// ([tops]), or with a sector of its inside nearly paper ([sectors]), is a line, an X or a tick through it, not a
/// shaded mark: score it unsure, so it is flagged, never read (scan.py `solid_marks`, ADR-0005). The [tops] test
/// skips a fill whose middle ([middles]) is its lightest part yet inked: pencil shine; an X is darkest there.
Map<String, List<List<double>>> solidMarks(Map<String, List<List<double>>> scores,
    Map<String, List<List<double>>> quarters, Map<String, List<List<double>>> tops,
    Map<String, List<List<List<double>>>> sectors, Thresholds th,
    [Map<String, List<List<double>>>? middles]) {
  final unsure = (th.low + th.high) / 2;
  final mids = middles ?? scores;
  bool line(String qid, int r, int c) {
    final q = quarters[qid]![r][c], sec = sectors[qid]![r][c], m = mids[qid]![r][c];
    final shine = m < scores[qid]![r][c] && m >= middleInk * th.low;
    return q < th.low || (q < strokeShare * tops[qid]![r][c] && !shine) || sec.first < tickShare * sec.last;
  }

  return {
    for (final MapEntry(key: qid, value: s) in scores.entries)
      qid: [
        for (var r = 0; r < s.length; r++)
          [for (var c = 0; c < s[r].length; c++) s[r][c] >= th.high && line(qid, r, c) ? unsure : s[r][c]]
      ]
  };
}

/// Cells left blank in the middle (under `low`) whose band towards the outline is dark: circled, or shaded around a
/// white middle; or with a loop drawn round the outside of the outline ([outsides]) (scan.py `circled`, ADR-0005).
/// The sheet's empty bubbles set the base, as the outline bleeds into every band alike.
Map<String, List<(int, int)>> circled(
    Map<String, List<List<double>>> scores, Map<String, List<List<double>>> rings, Thresholds th,
    [Map<String, List<List<double>>>? outsides]) {
  double bar(Map<String, List<List<double>>> bands, double share) {
    final empty = <double>[
      for (final MapEntry(key: qid, value: s) in scores.entries)
        for (var r = 0; r < s.length; r++)
          for (var c = 0; c < s[r].length; c++)
            if (s[r][c] < th.low) bands[qid]![r][c]
    ]..sort();
    return (empty.isEmpty ? 0.0 : _median(empty)) + share * (th.filled - th.empty);
  }

  final inside = bar(rings, circledShare), out = outsides == null ? null : bar(outsides, circledOutShare);
  return {
    for (final MapEntry(key: qid, value: s) in scores.entries)
      qid: [
        for (var r = 0; r < s.length; r++)
          for (var c = 0; c < s[r].length; c++)
            if (s[r][c] < th.low && (rings[qid]![r][c] >= inside || (out != null && outsides![qid]![r][c] >= out)))
              (r, c)
      ]
  };
}

/// Scale up fill scores where outlines show lost contrast. Only ever boosts, so it cannot hide a mark.
Map<String, List<List<double>>> compensateContrast(
    Map<String, List<List<double>>> scores, Map<String, double> contrast) {
  return {
    for (final MapEntry(key: qid, value: s) in scores.entries)
      qid: () {
        final k = (1.0 / math.max(contrast[qid]!, 1e-6)).clamp(1.0, maxBoost);
        return [for (final row in s) [for (final v in row) v * k]];
      }()
  };
}

double _median(List<double> sorted) {
  final n = sorted.length, m = n ~/ 2;
  return n.isOdd ? sorted[m] : (sorted[m - 1] + sorted[m]) / 2;
}

/// 1-D Otsu on sorted scores: the (lower, upper) cluster means of the split that maximises between-class variance.
(double, double)? _otsu(List<double> s) {
  var best = -1.0;
  (double, double)? split;
  final n = s.length;
  final csum = <double>[];
  for (final v in s) {
    csum.add((csum.isEmpty ? 0.0 : csum.last) + v);
  }
  for (var i = 1; i < n; i++) {
    final w0 = i / n, w1 = (n - i) / n;
    final m0 = csum[i - 1] / i;
    final m1 = (csum.last - csum[i - 1]) / (n - i);
    final v = w0 * w1 * (m1 - m0) * (m1 - m0);
    if (v > best) {
      best = v;
      split = (m0, m1);
    }
  }
  return split;
}

Thresholds sheetThresholds(List<double> allScores) {
  final s = [...allScores]..sort();
  var empty = _median(s), filled = _median(s) + 0.6;
  if (s.length >= 2) {
    final split = _otsu(s);
    if (split != null && split.$2 - split.$1 >= 0.2) {
      // the "empty" cluster is the bulk of the sheet: use its median, robust to faint marks
      final mid = (split.$1 + split.$2) / 2;
      empty = _median([for (final v in s) if (v < mid) v]);
      filled = split.$2;
    }
  }
  final gap = filled - empty;
  return Thresholds(
    empty: empty,
    filled: filled,
    ghost: math.max(empty + 0.15 * gap, 0.08),
    low: math.max(empty + 0.35 * gap, 0.15),
    high: math.max(empty + 0.65 * gap, 0.25),
  );
}

/// The thresholds of one printed block: [th], or the block's own when its marks are lighter (pencil sheen under a
/// darker ID), mostly answered ([expected] marks when full) and clear of its empties' noise (scan.py
/// `block_thresholds`, ADR-0005 2026-12-09).
Thresholds blockThresholds(List<double> scores, int expected, Thresholds th) {
  final s = [...scores]..sort();
  final split = s.length >= 2 ? _otsu(s) : null;
  if (split == null || split.$2 <= split.$1) return th; // all alike: no marks' cluster
  final mid = (split.$1 + split.$2) / 2;
  final lower = [for (final v in s) if (v < mid) v];
  final empty = _median(lower);
  final sigma = 1.4826 * _median([for (final v in lower) (v - empty).abs()]..sort());
  final gap = split.$2 - empty;
  if (s.where((v) => v >= mid).length < blockShare * expected || gap < blockGap || gap < blockSigmas * sigma) {
    return th;
  }
  final own = Thresholds(
      empty: empty, filled: split.$2, ghost: empty + 0.15 * gap, low: empty + 0.35 * gap, high: empty + 0.65 * gap);
  return own.high < th.high ? own : th;
}

/// First index of the largest score among [cols], like Python's `max(cols, key=...)`.
int _best(List<int> cols, List<double> scores) =>
    cols.reduce((a, b) => scores[b] > scores[a] ? b : a);

/// Read one row where exactly one mark is expected: (col, flag reason, cells involved, suggested col).
(int?, String?, List<int>, int?) _readRow(List<double> scores, Thresholds th) {
  final idx = List.generate(scores.length, (c) => c);
  final filled = [for (final c in idx) if (scores[c] >= th.high) c];
  final unsure = [for (final c in idx) if (th.low <= scores[c] && scores[c] < th.high) c];
  final ghosts = [for (final c in idx) if (th.ghost <= scores[c] && scores[c] < th.low) c];
  if (filled.length >= 2) return (null, 'multiple', [...filled, ...unsure], null);
  if (filled.length == 1) {
    if (unsure.isNotEmpty || ghosts.isNotEmpty) return (null, 'erased', [...filled, ...unsure, ...ghosts], filled[0]);
    return (filled[0], null, [], null);
  }
  if (unsure.isNotEmpty) return (null, 'ambiguous', unsure, _best(unsure, scores));
  // faint shading with no clear mark: not a confident blank, so flag it (ADR-0005)
  if (ghosts.isNotEmpty) return (null, 'ambiguous', ghosts, _best(ghosts, scores));
  return (null, null, [], null); // blank
}

(Object?, List<Flag>) readQuestion(Question q, List<List<double>> scores, Thresholds th) {
  final flags = <Flag>[];
  final rows = scores.length, cols = scores[0].length;

  switch (q.readRule) {
    case 'single':
      final values = <String?>[];
      for (var r = 0; r < rows; r++) {
        final (col, reason, cells, sugg) = _readRow(scores[r], th);
        values.add(col != null ? q.colLabels[col] : null);
        if (reason != null) {
          flags.add(Flag(questionId: q.id, reason: reason, cells: [for (final c in cells) (r, c)],
              suggestion: sugg != null ? q.colLabels[sugg] : null));
        } else if (col == null && q.required) {
          flags.add(Flag(questionId: q.id, reason: 'blank', cells: []));
        }
      }
      if (rows == 1) return (values[0], flags);
      // a matrix suggestion is the whole row list with the guess filled in
      return (values, [
        for (final f in flags)
          f.reason != 'blank' && f.cells.isNotEmpty
              ? Flag(questionId: f.questionId, reason: f.reason, cells: f.cells,
                  suggestion: [...values]..[f.cells[0].$1] = f.suggestion as String?)
              : f
      ]);

    case 'multi':
      final row = scores[0];
      final chosen = [for (var c = 0; c < row.length; c++) if (row[c] >= th.high) q.colLabels[c]];
      // a ghost too, as in a one-per-row question: a mark under glare can sink to a trace (ADR-0005)
      final unsure = [for (var c = 0; c < row.length; c++) if (th.ghost <= row[c] && row[c] < th.high) c];
      if (unsure.isNotEmpty) {
        flags.add(Flag(questionId: q.id, reason: 'ambiguous', cells: [for (final c in unsure) (0, c)], suggestion: chosen));
        return (null, flags);
      }
      if (chosen.isEmpty && q.required) flags.add(Flag(questionId: q.id, reason: 'blank', cells: []));
      return (chosen, flags);

    case 'digit_columns':
      final chars = <String>[], sugg = <String>[], reasons = <String>[];
      final cells = <(int, int)>[];
      for (var c = 0; c < cols; c++) {
        final (r, reason, cs, s) = _readRow([for (final row in scores) row[c]], th);
        if (reason != null) {
          reasons.add(reason);
          cells.addAll([for (final rr in cs) (rr, c)]);
          chars.add('?');
          sugg.add(s != null ? q.rowLabels[s] : '?');
        } else if (r == null) {
          chars.add(' ');
          sugg.add(' ');
        } else {
          chars.add(q.rowLabels[r]);
          sugg.add(q.rowLabels[r]);
        }
      }
      // Python's str.strip(): labels are digits, so only the gap spaces are whitespace
      final value = chars.join().trim();
      // a gap between digits ("12 4") is suspicious
      if (reasons.isEmpty && value.contains(' ')) {
        reasons.add('ambiguous');
        cells.addAll([for (var c = 0; c < chars.length; c++) if (chars[c] == ' ') (0, c)]);
      }
      if (reasons.isNotEmpty) {
        final reason = reasons.contains('multiple') ? 'multiple' : reasons[0];
        flags.add(Flag(questionId: q.id, reason: reason, cells: cells, suggestion: sugg.join().trim()));
        return (null, flags);
      }
      if (value.isEmpty && q.required) flags.add(Flag(questionId: q.id, reason: 'blank', cells: []));
      return (value, flags);

    case 'ranking':
      final positions = <String, int?>{};
      for (var r = 0; r < rows; r++) {
        final (col, reason, cells, sugg) = _readRow(scores[r], th);
        if (reason != null) flags.add(Flag(questionId: q.id, reason: reason, cells: [for (final c in cells) (r, c)]));
        positions[q.rowLabels[r]] = col ?? sugg;
      }
      if (flags.isNotEmpty) return (null, flags);
      final used = positions.values.nonNulls.toList();
      if (used.isEmpty) {
        if (q.required) flags.add(Flag(questionId: q.id, reason: 'blank', cells: []));
        return (null, flags);
      }
      if (used.length != rows || used.toSet().length != used.length) {
        final dup = [
          for (var r = 0; r < rows; r++)
            if (positions[q.rowLabels[r]] != null) (r, positions[q.rowLabels[r]]!)
        ];
        flags.add(Flag(questionId: q.id, reason: 'invalid_rank', cells: dup));
        return (null, flags);
      }
      // every position is set here; List.sort isn't stable but the positions are distinct
      final order = positions.keys.toList()..sort((a, b) => positions[a]!.compareTo(positions[b]!));
      return (order, flags);
  }
  throw ArgumentError("unknown read rule '${q.readRule}'");
}
