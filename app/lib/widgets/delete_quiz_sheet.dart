import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../screens/results_screen.dart';
import '../theme.dart';
import 'class_dot.dart';
import 'page.dart';

/// Asks before deleting the quiz; deleting returns Home. [context] stays open under the sheet for Export.
Future<void> showDeleteQuizSheet(BuildContext context, int quizId) => showPaperSheet(
      context,
      (_) => DeleteQuizSheet(quizId: quizId, onExport: (classes) => openResultsToExport(context, quizId, classes)),
    );

class DeleteQuizSheet extends ConsumerWidget {
  const DeleteQuizSheet({super.key, required this.quizId, required this.onExport});

  final int quizId;
  final void Function(List<ClassProgress> classes) onExport;

  Future<void> _delete(BuildContext context, WidgetRef ref, {bool withRetakes = false}) async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(dbProvider).deleteQuiz(quizId, withRetakes: withRetakes);
      nav.popUntil((route) => route.isFirst);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not delete the quiz. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Live<(QuizSummary, List<Quiz>, int)?>(
      load: (db) async {
        final quiz = await db.getQuiz(quizId);
        if (quiz == null) return null;
        final retakes = await db.retakesOf(quizId);
        return ((await quizSummaries(db, only: quiz)).single, retakes, [for (final r in retakes) (await db.sheetsFor(r.id)).length].fold(0, (a, b) => a + b));
      },
      builder: (context, loaded) {
        if (loaded == null) return const SizedBox.shrink(); // just deleted, on its way Home
        final (q, retakes, onRetakes) = loaded;
        final p = context.palette;
        final n = q.own.length;
        final sheets = retakes.isEmpty ? '$n' : '$n here, $onRetakes on retake quizzes';
        final notScanned = [for (final c in q.classes) if (!q.hasSheets(c)) c.name];
        final scanned = [for (final c in q.classes) if (q.hasSheets(c)) c];

        Widget count(String label, String value) {
          final name = Text(label, style: sheetText(15, color: p.muted));
          final amount = sheetText(15, weight: FontWeight.w700, color: p.ink);
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
            child: largeText(context)
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, Text(value, style: amount)])
                : Row(spacing: 12, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    name,
                    Expanded(child: Text(value, textAlign: TextAlign.right, style: amount)),
                  ]),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(spacing: 10, children: [
              Icon(Icons.error_outline, size: 22, color: p.red),
              Expanded(
                child: Text('Delete ${q.quiz.name}?', style: sheetTitle(p.ink)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 14),
              child: Text('This cannot be undone. The quiz, its answer key and every sheet scanned for it are deleted.',
                  style: sheetText(16, color: p.ink).copyWith(height: 1.5)),
            ),
            Divider(height: 1, thickness: 1, color: p.hairline),
            count('Scanned sheets', sheets),
            count('Student summaries to redo', sheets),
            count('Classes affected', q.classes.isEmpty ? 'None' : q.classes.map((c) => shortClassName(c.name)).join(', ')),
            if (notScanned.isNotEmpty)
              NoteBox(
                '${joinNames(notScanned)} ${notScanned.length == 1 ? 'has' : 'have'} not been scanned yet. Deleting now also cancels the quiz for them.',
                margin: const EdgeInsets.only(top: 12),
              ),
            if (retakes.isNotEmpty)
              NoteBox(
                '${q.quiz.name} has ${plural(retakes.length, 'retake quiz', 'retake quizzes')} (${joinNames([for (final r in retakes) r.name])}) with ${plural(onRetakes, 'sheet')}. '
                'Delete only this quiz, and the retake quizzes stay as quizzes of their own, with their sheets. They stop counting as tries for ${q.quiz.name}.',
                margin: const EdgeInsets.only(top: 12),
              ),
            if (n > 0) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 14),
                child: Text('Export the results first if you might need the scores later.', style: sheetText(14, color: p.muted).copyWith(height: 1.45)),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                onPressed: () {
                  Navigator.pop(context);
                  onExport(scanned);
                },
                child: const Text('Export results first'),
              ),
            ],
            const SizedBox(height: 10),
            FilledButton(
                style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                onPressed: () => Navigator.pop(context),
                child: const Text('Keep this quiz')),
            const SizedBox(height: 8),
            DangerButton(
                retakes.isNotEmpty ? 'Delete only this quiz' : n == 0 ? 'Delete quiz' : 'Delete quiz and ${plural(n, 'sheet')}',
                onPressed: () => _delete(context, ref)),
            if (retakes.isNotEmpty) ...[
              const SizedBox(height: 8),
              DangerButton('Delete this quiz and its retakes · ${plural(n + onRetakes, 'sheet')}', onPressed: () => _delete(context, ref, withRetakes: true)),
            ],
          ]),
        );
      },
    );
  }
}
