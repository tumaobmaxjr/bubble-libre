import '../sheet/template.dart';
import 'quiz_data.dart';

class ClassStats {
  const ClassStats(this.counted, this.passed, this.mps, this.bands);

  /// Sheets with a final score, and those of them at the pass mark or above.
  final int counted, passed;

  /// Mean percent score. Null when nothing is counted.
  final double? mps;

  /// Ten bands: band i holds percents in [10i, 10i+10), with 100 in band 9.
  final List<int> bands;

  /// The Results chart's bands: <50, 50–69, 70–79, 80–89, 90+.
  List<int> get resultBands => [bands.take(5).fold(0, (a, b) => a + b), bands[5] + bands[6], bands[7], bands[8], bands[9]];
}

/// [zeros] are the Missed students who count as 0: scored 0 in every number, so below pass too.
ClassStats classStats(List<SheetView> sheets, int passPercent, {int zeros = 0}) {
  final bands = List.filled(10, 0);
  final percents = <double>[];
  for (final p in [for (final s in sheets) ?s.percent, ...List.filled(zeros, 0.0)]) {
    percents.add(p);
    bands[(p ~/ 10).clamp(0, 9)]++;
  }
  return ClassStats(
    percents.length,
    percents.where((p) => p >= passPercent).length,
    percents.isEmpty ? null : percents.reduce((a, b) => a + b) / percents.length,
    bands,
  );
}

class ItemStat {
  const ItemStat(this.questionId, this.label, this.right, this.counted, this.topWrong, this.topWrongCount, this.picks);
  final String questionId, label;
  final int right, counted;
  final String? topWrong;
  final int topWrongCount;

  /// How many sheets gave each answer, right or wrong; no answer counts as [blank].
  final Map<String, int> picks;

  double get percent => counted == 0 ? 0 : 100 * right / counted;
}

/// What a sheet with no answer on a question counts as.
const blank = 'Blank';

List<ItemStat> itemAnalysis(List<SheetView> sheets, Template t) {
  final done = [for (final s in sheets) if (s.score != null) s];
  final out = <ItemStat>[];
  for (final q in t.questions) {
    var right = 0, counted = 0;
    final wrong = <String, int>{}, picks = <String, int>{};
    for (final s in done) {
      final qs = s.grade?.questions.where((x) => x.questionId == q.id).firstOrNull;
      if (qs == null || qs.maxPoints <= 0) continue;
      counted++;
      final r = qs.response;
      final text = switch (r) { null || '' => blank, List l when l.isEmpty => blank, List l => l.join(', '), _ => '$r' };
      picks[text] = (picks[text] ?? 0) + 1;
      if (qs.points == qs.maxPoints) {
        right++;
        continue;
      }
      wrong[text] = (wrong[text] ?? 0) + 1;
    }
    if (counted == 0) continue;
    // Ties go to the answer seen first.
    final top = wrong.entries.fold<MapEntry<String, int>?>(null, (a, e) => a == null || e.value > a.value ? e : a);
    out.add(ItemStat(q.id, q.label, right, counted, top?.key, top?.value ?? 0, picks));
  }
  return out;
}

/// [itemAnalysis] of each set by itself: question 7 of Set A is not question 7 of Set B. One entry, with no letter, on a
/// quiz with one set.
List<({String? set, List<ItemStat> items})> itemAnalysisBySet(QuizKeys keys, List<SheetView> sheets, Template t) => keys.sets.isEmpty
    ? [(set: null, items: itemAnalysis(sheets, t))]
    : [for (final l in keys.letters) (set: l, items: itemAnalysis([for (final s in sheets) if (s.set == l) s], t))];

/// The question missed most on any set, and its set; null when nothing is scored.
({String? set, ItemStat item})? hardestOfSets(List<({String? set, List<ItemStat> items})> sets) {
  ({String? set, ItemStat item})? worst;
  for (final s in sets) {
    if (hardestFirst(s.items).firstOrNull case final i? when worst == null || i.percent < worst.item.percent) worst = (set: s.set, item: i);
  }
  return worst;
}

/// Lowest percent first; ties go to the lower question number, as [items] are in question order.
List<ItemStat> hardestFirst(List<ItemStat> items) => [...items]
  // sort is not stable, so break ties by question order explicitly.
  ..sort((a, b) => a.percent != b.percent ? a.percent.compareTo(b.percent) : items.indexOf(a).compareTo(items.indexOf(b)));

typedef ItemFinding = ({String question, int right, int total, String answer, String? mostChosenWrong, int mostChosenCount, bool spread});

/// What to say about one question. [ItemFinding.spread]: no wrong answer has more than half of the wrong picks.
/// [set] names its set, on a quiz with more than one.
ItemFinding finding(ItemStat s, String? keyJson, {String? set}) => (
      question: '${set == null ? '' : 'Set $set '}Q${s.label.replaceAll('.', '')}',
      right: s.right,
      total: s.counted,
      answer: keyAnswer(keyJson, s.questionId),
      mostChosenWrong: s.topWrong,
      mostChosenCount: s.topWrongCount,
      spread: s.topWrongCount * 2 <= s.counted - s.right,
    );

/// One line on the question a class found hardest; ties go to the earliest question.
String hardestLine(List<ItemStat> items) {
  final hardest = items.reduce((a, b) => b.percent < a.percent ? b : a);
  if (hardest.right == hardest.counted) return 'No question was missed';
  final q = 'Q${hardest.label.replaceAll('.', '')}';
  return hardest.percent < 50 ? '$q was missed by most of the class' : '$q was missed the most';
}
