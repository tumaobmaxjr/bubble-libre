import 'dart:convert';
import 'dart:io';

import 'package:bubblelibre/data/grade.dart';
import 'package:bubblelibre/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

// keyFromScan only reads `id` and `questions[].id/.answerType` from the template, so the test
// feeds it a stand-in with those fields (the real Template comes from the sheet package).
class _Q {
  _Q(this.id, this.answerType);
  final String id, answerType;
}

class _T {
  _T(this.id, this.questions);
  final int id;
  final List<_Q> questions;
}

void main() {
  final fx = jsonDecode(File('test/fixtures/grade.json').readAsStringSync())
      as Map<String, dynamic>;

  test('scoreQuestion matches the Python engine', () {
    for (final c in fx['score'] as List) {
      expect(scoreQuestion(c['response'], (c['key'] as Map).cast<String, dynamic>()),
          closeTo((c['expected'] as num).toDouble(), 1e-12),
          reason: '$c');
    }
  });

  test('grade matches the Python engine', () {
    for (final c in fx['grade'] as List) {
      final g = grade((c['responses'] as Map).cast<String, Object?>(),
          (c['key'] as Map).cast<String, dynamic>(), {...(c['flagged'] as List).cast<String>()});
      expect(g.score, c['score'] == null ? isNull : closeTo((c['score'] as num).toDouble(), 1e-12),
          reason: '$c');
      expect(g.maxScore, closeTo((c['max_score'] as num).toDouble(), 1e-12));
      expect(g.status, c['status']);
    }
  });

  test('keyFromScan matches the Python engine', () {
    final t = _T(fx['template_id'] as int, [
      for (final q in fx['template_questions'] as List) _Q(q['id'], q['answer_type'])
    ]);
    for (final c in fx['key_from_scan'] as List) {
      final o = ScanOutcome(
        templateId: fx['template_id'] as int,
        responses: (c['outcome']['responses'] as Map).cast<String, Object?>(),
        flags: [
          for (final f in c['outcome']['flags'] as List)
            Flag(
              questionId: f['question'],
              reason: f['reason'],
              cells: [for (final x in f['cells'] as List) (x[0] as int, x[1] as int)],
              suggestion: f['suggestion'],
            )
        ],
      );
      final r = keyFromScan(o, t);
      expect(jsonDecode(jsonEncode(r.key)), c['key']);
      expect(r.toFix, c['to_fix']);
    }
  });
}
