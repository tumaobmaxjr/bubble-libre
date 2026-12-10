import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/answer_input.dart';
import '../widgets/page.dart';
import '../widgets/type_score_sheet.dart' show confirmReplaceMark;

/// Typing a student's answers for a quiz they have no sheet on (a new typed result), or fixing a typed result's ([sheetId]).
/// Every question of the quiz's sheet is here; a blank one counts as blank. Nothing is written until Save.
class TypeAnswersScreen extends ConsumerStatefulWidget {
  const TypeAnswersScreen({super.key, required this.quiz, required this.student, this.sheetId, this.initial = const {}, this.mark});

  final Quiz quiz;
  final Student student;

  /// The typed sheet being edited; null for a new one.
  final int? sheetId;
  final Map<String, Object?> initial;

  /// The student's Excused or Exempt mark, which saving replaces after a question.
  final String? mark;

  @override
  ConsumerState<TypeAnswersScreen> createState() => _TypeAnswersScreenState();
}

class _TypeAnswersScreenState extends ConsumerState<TypeAnswersScreen> {
  late final _answers = {...widget.initial};
  var _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    final nav = Navigator.of(context), messenger = ScaffoldMessenger.of(context), db = ref.read(dbProvider);
    if (widget.mark != null && !await confirmReplaceMark(context, firstNameOf(widget.student.name), widget.mark!, 'typed answers')) return;
    _busy = true;
    try {
      final id = widget.sheetId;
      if (id == null) {
        await db.addTypedSheet(quizId: widget.quiz.id, classListId: widget.student.classListId, studentRowId: widget.student.id, responses: _answers);
      } else {
        await db.updateTypedSheet(id, responses: _answers);
      }
      nav.pop(true);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't save. Try again.")));
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final questions = [for (final q in templateOf(widget.quiz).questions) if (q.answerType != 'code') q];
    return TitledPage(
      title: widget.sheetId == null ? 'Type answers' : 'Edit answers',
      subtitle: '${lastFirst(widget.student.name)}, ${widget.quiz.name}',
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 16),
        itemCount: questions.length,
        itemBuilder: (_, i) {
          final q = questions[i];
          return Semantics(
            container: true,
            label: 'Question ${q.id.toUpperCase()}',
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 40, child: Padding(padding: const EdgeInsets.only(top: 14), child: Text(q.id.toUpperCase(), style: sheetText(15, weight: FontWeight.w700, color: p.muted, tabular: true)))),
                Expanded(child: AnswerInput(question: q, value: _answers[q.id], onChanged: (v) => setState(() => _answers[q.id] = v))),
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
