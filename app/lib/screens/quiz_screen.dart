import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../sheet/pdf.dart';
import '../theme.dart';
import '../widgets/page.dart';
import 'sections_editor_screen.dart';

/// One quiz: print it, then its answer key, scanning and results.
class QuizScreen extends ConsumerWidget {
  const QuizScreen({super.key, required this.quizId});

  final int quizId;

  Future<void> _print(BuildContext context, WidgetRef ref, Quiz quiz) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final pdf = await sheetPdf(templateOf(quiz));
      if (await ref.read(printPdfProvider)(pdf, quiz.name)) await ref.read(dbProvider).markPrinted(quiz.id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not print: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Live(
      load: (db) => db.getQuiz(quizId),
      builder: (context, Quiz? quiz) {
        if (quiz == null) return const Scaffold();
        final t = templateOf(quiz);
        final printed = quiz.printedAt != null;
        final spec = specOf(quiz);
        final paper = t.widthMm < 212 ? 'A4' : 'Letter';
        return TitledPage(
          title: quiz.name,
          subtitle: '${plural(questionCount(t), 'question')}, $paper${printed ? ', printed' : ''}',
          actions: [
            if (spec != null)
              TextButton(
                // A printed quiz is locked: printed sheets must never be read against a changed layout.
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SectionsEditorScreen(
                        paper: spec['paper'] as String? ?? 'a4', spec: spec, quizId: printed ? null : quiz.id),
                  ),
                ),
                child: Text(printed ? 'Edit a copy' : 'Edit'),
              ),
          ],
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: Text('Print one copy, then photocopy the rest.', style: sheetText(15, color: pencilText)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: printed
                    ? OutlinedButton(onPressed: () => _print(context, ref, quiz), child: const Text('Print'))
                    : FilledButton(onPressed: () => _print(context, ref, quiz), child: const Text('Print')),
              ),
            ],
          ),
        );
      },
    );
  }
}
