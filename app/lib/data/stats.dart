import '../sheet/template.dart';
import 'quiz_data.dart';

class ClassStats {
  const ClassStats(this.counted, this.waiting, this.passed, this.mps, this.highest, this.lowest, this.bands);

  /// Sheets with a final score / sheets still waiting for a check.
  final int counted, waiting, passed;

  /// Mean percent score; highest and lowest are in points. Null when nothing is counted.
  final double? mps, highest, lowest;

  /// Ten bands: band i holds percents in [10i, 10i+10), with 100 in band 9.
  final List<int> bands;

  /// The Results chart's bands: <50, 50–69, 70–79, 80–89, 90+.
  List<int> get resultBands => [bands.take(5).fold(0, (a, b) => a + b), bands[5] + bands[6], bands[7], bands[8], bands[9]];
}

ClassStats classStats(List<SheetView> sheets, int passPercent) {
  final bands = List.filled(10, 0);
  final percents = <double>[], scores = <double>[];
  for (final s in sheets) {
    final p = s.percent, pts = s.score;
    if (p == null || pts == null) continue;
    percents.add(p);
    scores.add(pts);
    bands[(p ~/ 10).clamp(0, 9)]++;
  }
  final none = percents.isEmpty;
  return ClassStats(
    percents.length,
    sheets.length - percents.length,
    percents.where((p) => p >= passPercent).length,
    none ? null : percents.reduce((a, b) => a + b) / percents.length,
    none ? null : scores.reduce((a, b) => a > b ? a : b),
    none ? null : scores.reduce((a, b) => a < b ? a : b),
    bands,
  );
}

class ItemStat {
  const ItemStat(this.questionId, this.label, this.right, this.counted, this.topWrong, this.topWrongCount);
  final String questionId, label;
  final int right, counted;
  final String? topWrong;
  final int topWrongCount;

  double get percent => counted == 0 ? 0 : 100 * right / counted;
}

List<ItemStat> itemAnalysis(List<SheetView> sheets, Template t) {
  final done = [for (final s in sheets) if (s.score != null) s];
  final out = <ItemStat>[];
  for (final q in t.questions) {
    var right = 0, counted = 0;
    final wrong = <String, int>{};
    for (final s in done) {
      final qs = s.grade?.questions.where((x) => x.questionId == q.id).firstOrNull;
      if (qs == null || qs.maxPoints <= 0) continue;
      counted++;
      if (qs.points == qs.maxPoints) {
        right++;
        continue;
      }
      final r = qs.response;
      final text = switch (r) { null || '' => 'Blank', List l when l.isEmpty => 'Blank', List l => l.join(', '), _ => '$r' };
      wrong[text] = (wrong[text] ?? 0) + 1;
    }
    if (counted == 0) continue;
    // Ties go to the answer seen first.
    final top = wrong.entries.fold<MapEntry<String, int>?>(null, (a, e) => a == null || e.value > a.value ? e : a);
    out.add(ItemStat(q.id, q.label, right, counted, top?.key, top?.value ?? 0));
  }
  return out;
}

/// One line on the question a class found hardest; ties go to the earliest question.
String hardestLine(List<ItemStat> items) {
  final hardest = items.reduce((a, b) => b.percent < a.percent ? b : a);
  if (hardest.right == hardest.counted) return 'No question was missed';
  final q = 'Q${hardest.label.replaceAll('.', '')}';
  return hardest.percent < 50 ? '$q was missed by most of the class' : '$q was missed the most';
}
