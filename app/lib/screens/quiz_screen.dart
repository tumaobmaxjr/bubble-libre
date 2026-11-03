import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../sheet/pdf.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/highlight.dart';
import '../widgets/ruled.dart';
import 'key_screen.dart';
import 'results_screen.dart';
import 'scan_screen.dart';
import 'sections_editor_screen.dart';

/// One quiz: print it, then its answer key, scanning and results.
class QuizScreen extends ConsumerWidget {
  const QuizScreen({super.key, required this.quizId});

  final int quizId;

  Future<void> _print(BuildContext context, WidgetRef ref, Quiz quiz) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final pdf = await sheetPdf(templateOf(quiz));
      // Locked before the OS print dialog: whatever it returns, the sheet may have reached a printer.
      await ref.read(dbProvider).markPrinted(quiz.id);
      await ref.read(printPdfProvider)(pdf, quiz.name);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not print. Try again.')));
    }
  }

  void _open(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  Widget _resultsRow(BuildContext context, Quiz quiz, ClassList list, List<SheetView> sheets) {
    final toCheck = sheets.fold(0, (n, s) => n + s.toCheck);
    return RuledRow(
      title: const Text('Results'),
      subtitle: Text('${list.name}, ${plural(sheets.length, 'student')}'),
      trailing: toCheck > 0 ? Highlight(child: Text('$toCheck to check')) : null,
      onTap: () => _open(context, ResultsScreen(quizId: quiz.id, classListId: list.id)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Live(
      load: (db) async {
        final quiz = await db.getQuiz(quizId);
        if (quiz == null) return null;
        final lists = {for (final c in await db.allClassLists()) c.id: c};
        return (quiz, await sheetViews(db, quiz), lists);
      },
      builder: (context, (Quiz, List<SheetView>, Map<int, ClassList>)? data) {
        if (data == null) return const Scaffold();
        final (quiz, sheets, lists) = data;
        final t = templateOf(quiz);
        final printed = quiz.printedAt != null;
        final locked = AppDb.isLocked(quiz, scanned: sheets.isNotEmpty);
        final spec = specOf(quiz);
        final paper = t.widthMm < 212 ? 'A4' : 'Letter';
        return TitledPage(
          title: quiz.name,
          subtitle: '${plural(questionCount(t), 'question')}, $paper${printed ? ', printed' : ''}',
          actions: [
            if (spec != null)
              TextButton(
                // A locked quiz is copied to edit: printed sheets must never be read against a changed layout.
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SectionsEditorScreen(
                        paper: spec['paper'] as String? ?? 'a4', spec: spec, quizId: locked ? null : quiz.id),
                  ),
                ),
                child: Text(locked ? 'Edit a copy' : 'Edit'),
              ),
          ],
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: Text('Print one copy, then photocopy the rest.', style: sheetText(15, color: context.palette.muted)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: printed
                    ? OutlinedButton(onPressed: () => _print(context, ref, quiz), child: const Text('Print'))
                    : FilledButton(onPressed: () => _print(context, ref, quiz), child: const Text('Print')),
              ),
              const SizedBox(height: 20),
              RuledList(rows: [
                RuledRow(
                  title: const Text('Answer key'),
                  subtitle: Text(quiz.keyJson == null ? 'Not set yet' : 'Set'),
                  onTap: () => _open(context, KeyScreen(quizId: quiz.id)),
                ),
                RuledRow(
                  title: const Text('Scan'),
                  subtitle: Text(quiz.keyJson == null ? 'Set the answer key first' : 'Pick a class, then scan the stack'),
                  onTap: quiz.keyJson == null ? null : () => _open(context, ScanScreen(quizId: quiz.id)),
                ),
                for (final classId in {for (final s in sheets) s.row.classListId})
                  _resultsRow(context, quiz, lists[classId]!, [for (final s in sheets) if (s.row.classListId == classId) s]),
              ]),
            ],
          ),
        );
      },
    );
  }
}
