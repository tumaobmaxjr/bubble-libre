// Port of engine/bubblelibre/grade.py. Keep the two in step; test/data/grade_parity_test.dart
// checks this file against fixtures computed by the Python engine.
import '../engine/engine.dart';

const scoringRules = ['exact', 'partial', 'tolerance', 'per_position', 'record_only', 'any_of', 'everyone', 'partial_right', 'partial_letters'];

class QuestionScore {
  const QuestionScore(this.questionId, this.response, this.points, this.maxPoints, this.needsReview);
  final String questionId;
  final Object? response;
  final double points, maxPoints;
  final bool needsReview;
}

class Grade {
  const Grade(this.score, this.maxScore, this.questions);

  /// Null while a flag on a scored question is unchecked.
  final double? score;
  final double maxScore;
  final List<QuestionScore> questions;

  bool get needsReview => questions.any((q) => q.needsReview);
  String get status => score == null ? 'needs review' : 'ok';
}

bool _sameItems(List a, List b) {
  final x = [...a]..sort(), y = [...b]..sort();
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}

bool _digits(Object? v) => v is String && RegExp(r'^[0-9]+$').hasMatch(v);

/// Fraction of the question's points earned, in [0, 1].
double scoreQuestion(Object? response, Map<String, dynamic> k) {
  final rule = (k['scoring'] ?? 'exact') as String;
  final answer = k['answer'];
  if (rule == 'everyone') return 1.0; // a thrown-out item: full points, blank included
  if (response == null || rule == 'record_only') return 0.0;
  switch (rule) {
    case 'any_of':
      return (answer as List).contains(response) ? 1.0 : 0.0;
    case 'partial_right':
      final correct = (answer as List).toSet();
      return (response as List).toSet().intersection(correct).length / correct.length;
    case 'partial_letters': // each letter judged: a right one shaded, a wrong one left blank
      if ((response as List).isEmpty) return 0.0;
      final chosen = response.toSet(), correct = (answer as List).toSet(), n = (k['options'] as num).toInt();
      return (chosen.intersection(correct).length + n - chosen.union(correct).length) / n;
    case 'exact':
      if (answer is List) {
        return response is List && _sameItems(response, answer) ? 1.0 : 0.0;
      }
      if (_digits(response) && _digits(answer)) {
        return BigInt.parse(response as String) == BigInt.parse(answer as String) ? 1.0 : 0.0; // "042" == "42"
      }
      return response == answer ? 1.0 : 0.0;
    case 'partial':
      final correct = (answer as List).toSet(), chosen = (response as List).toSet();
      final v = (chosen.intersection(correct).length - chosen.difference(correct).length) /
          correct.length;
      return v < 0 ? 0.0 : v;
    case 'tolerance':
      final r = double.tryParse('$response'), a = double.tryParse('$answer');
      if (r == null || a == null) return 0.0;
      return (r - a).abs() <= ((k['tolerance'] ?? 0) as num).toDouble() ? 1.0 : 0.0;
    case 'per_position':
      final a = answer as List;
      if (response is! List || response.length != a.length) return 0.0;
      var same = 0;
      for (var i = 0; i < a.length; i++) {
        if (response[i] == a[i]) same++;
      }
      return same / a.length;
  }
  throw ArgumentError('unknown scoring rule $rule');
}

Grade grade(Map<String, Object?> responses, Map<String, dynamic> key, Set<String> flagged) {
  final questions = (key['questions'] ?? <String, dynamic>{}) as Map;
  final out = <QuestionScore>[];
  var total = 0.0, maximum = 0.0, unchecked = false;
  responses.forEach((qid, response) {
    final k = ((questions[qid] ?? {'scoring': 'record_only'}) as Map).cast<String, dynamic>();
    final rule = (k['scoring'] ?? 'exact') as String;
    final pts = rule != 'record_only' ? ((k['points'] ?? 1) as num).toDouble() : 0.0;
    final earned = scoreQuestion(response, k) * pts;
    out.add(QuestionScore(qid, response, earned, pts, flagged.contains(qid)));
    total += earned;
    maximum += pts;
    unchecked |= flagged.contains(qid) && rule != 'record_only' && rule != 'everyone';
  });
  return Grade(unchecked ? null : total, maximum, out);
}

bool _isEmpty(Object? r) => r == null || r == '' || (r is List && r.isEmpty);

/// Build an answer key from a scanned key sheet. `toFix` lists scored questions that are flagged
/// or blank, for the teacher to fix; a flagged question keeps the engine's suggestion, a blank
/// one is left out. [t] needs `id` and `questions` (each with `id`, `answerType`): the sheet
/// package's Template.
// shortcut: t is dynamic (needs .id, .questions[].id/.answerType) so the parity test can pass a fake; type it as Template once grade fixtures carry full templates.
({Map<String, dynamic> key, List<String> toFix}) keyFromScan(ScanOutcome o, dynamic t) {
  final flagged = {for (final f in o.flags) f.questionId: f};
  final questions = <String, dynamic>{};
  final toFix = <String>[];
  for (final q in t.questions) {
    final String id = q.id, type = q.answerType;
    if (type == 'code') continue;
    if (type == 'matrix' || type == 'ordinal_scale') {
      questions[id] = {'scoring': 'record_only'};
      continue;
    }
    var r = o.responses[id];
    if (flagged.containsKey(id)) {
      r = flagged[id]!.suggestion;
      toFix.add(id);
    } else if (_isEmpty(r)) {
      r = null;
      toFix.add(id);
    }
    if (!_isEmpty(r)) questions[id] = {'answer': r};
  }
  toFix.sort();
  return (key: {'template_id': t.id, 'questions': questions}, toFix: toFix);
}
