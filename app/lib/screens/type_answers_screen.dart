import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/answer_input.dart';
import '../widgets/page.dart';
import '../widgets/type_score_sheet.dart' show ReasonChips, confirmReplaceMark;

/// Typing a student's answers for a quiz they have no sheet on (a new typed result), or fixing a typed result's ([sheetId]).
/// Every question of the quiz's sheet is here; a blank one counts as blank. Nothing is written until Save.
class TypeAnswersScreen extends ConsumerStatefulWidget {
  const TypeAnswersScreen({super.key, required this.quiz, required this.student, this.sheetId, this.initial = const {}, this.initialReason, this.mark});

  final Quiz quiz;
  final Student student;

  /// The typed sheet being edited; null for a new one.
  final int? sheetId;
  final Map<String, Object?> initial;

  /// The reason a typed result being edited already has; it stays unless changed.
  final String? initialReason;

  /// The student's Excused or Exempt mark, which saving replaces after a question.
  final String? mark;

  @override
  ConsumerState<TypeAnswersScreen> createState() => _TypeAnswersScreenState();
}

class _TypeAnswersScreenState extends ConsumerState<TypeAnswersScreen> {
  late final _answers = {...widget.initial};
  late var _reason = widget.initialReason;
  var _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    _busy = true; // from the first tap: a second one while a dialog opens would open another
    final nav = Navigator.of(context), messenger = ScaffoldMessenger.of(context), db = ref.read(dbProvider);
    try {
      final half = [
        for (final q in _questions)
          if (answerKind(q) == 'rank' && rankingOrder(q, _answers[q.id]).contains(null) && rankingOrder(q, _answers[q.id]).any((x) => x != null)) q.id.toUpperCase()
      ];
      if (half.isNotEmpty && !await _confirmHalfRanked(half)) return;
      if (!mounted) return;
      if (widget.mark != null && !await confirmReplaceMark(context, firstNameOf(widget.student.name), widget.mark!, 'typed answers')) return;
      final answers = {for (final q in _questions) q.id: settledAnswer(q, _answers[q.id])};
      final id = widget.sheetId;
      if (id == null) {
        await db.addTypedSheet(quizId: widget.quiz.id, classListId: widget.student.classListId, studentRowId: widget.student.id, responses: answers, reason: _reason);
      } else {
        await db.updateTypedSheet(id, responses: answers, reason: Value(_reason));
      }
      nav.pop(true);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't save. Try again.")));
    } finally {
      _busy = false;
    }
  }

  Future<bool> _confirmHalfRanked(List<String> ids) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(ids.length == 1
              ? "${ids.first} isn't fully ranked; it will be saved blank. Save anyway?"
              : "${ids.join(', ')} aren't fully ranked; they will be saved blank. Save anyway?"),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save anyway')),
          ],
        ),
      ) ==
      true;

  late final _questions = [for (final q in templateOf(widget.quiz).questions) if (q.answerType != 'code') q];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final questions = _questions;
    return TitledPage(
      title: widget.sheetId == null ? 'Type answers' : 'Edit answers',
      subtitle: '${lastFirst(widget.student.name)}, ${widget.quiz.name}',
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 16),
        itemCount: questions.length + 1,
        itemBuilder: (_, i) {
          if (i == questions.length) return Padding(padding: const EdgeInsets.only(top: 16), child: ReasonChips(_reason, (r) => setState(() => _reason = r)));
          final q = questions[i];
          return Semantics(
            container: true,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 6, left: 2), child: Text(q.id.toUpperCase(), semanticsLabel: 'Question ${q.id.toUpperCase()}', style: sheetText(14, weight: FontWeight.w700, color: p.muted, tabular: true))),
                AnswerInput(question: q, clearable: true, value: _answers[q.id], onChanged: (v) => setState(() => _answers[q.id] = v)),
              ]),
            ),
          );
        },
      ),
      bottom: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), textStyle: sheetText(16, weight: FontWeight.w700)),
        onPressed: _save,
        child: const Text('Save'),
      ),
    );
  }
}
