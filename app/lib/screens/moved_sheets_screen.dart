import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/page.dart';
import 'scan_flow.dart';
import 'student_sheet_screen.dart';

/// The sheets this visit to the scanner saved somewhere other than the quiz and class being scanned.
class MovedSheetsScreen extends StatelessWidget {
  const MovedSheetsScreen({super.key, required this.flow});

  final ScanFlow flow;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: flow,
    builder: (context, _) => Live(
      load: (db) async {
        final ids = flow.movedThisVisit;
        final students = {for (final s in await db.allStudents(includeRemoved: true)) s.id: s};
        final lists = {for (final c in await db.allClassLists()) c.id: c};
        final rows = [
          for (final r in await (db.select(db.sheets)..where((s) => s.id.isIn(ids))).get())
            if (await db.getQuiz(r.quizId) case final quiz?) (r, quiz, lists[r.classListId], students[r.studentRowId]),
        ];
        final from = flow.quizId == null ? null : await db.getQuiz(flow.quizId!);
        final fromClass = flow.classId == null ? null : lists[flow.classId!];
        return (rows, from, fromClass);
      },
      builder: (context, (List<(SheetRow, Quiz, ClassList?, Student?)>, Quiz?, ClassList?) data) {
        final (rows, from, fromClass) = data;
        final p = context.palette;
        return TitledPage(
          title: '${plural(rows.length, 'sheet')} moved',
          subtitle:
              "These didn't belong to ${[?from?.name, ?fromClass?.name].join(', ')}, so they were saved where they belong.",
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              for (final (row, quiz, list, student) in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(14)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          row.movedFrom == 'quiz' ? 'Another quiz' : 'Another class, same quiz',
                          style: sheetText(12, weight: FontWeight.w800, color: p.muted),
                        ),
                        Text(
                          student?.name ?? 'Sheet not matched',
                          style: sheetText(17, weight: FontWeight.w800, color: p.ink),
                        ),
                        Text(
                          row.movedFrom == 'quiz' ? 'Saved to ${quiz.name}' : 'Saved to ${list?.name ?? ''}',
                          style: sheetText(15, color: p.ink),
                        ),
                        if (row.movedFrom == 'quiz' && list != null)
                          Text(list.name, style: sheetText(12, color: p.muted)),
                        Row(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48))),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => StudentSheetScreen(quizId: quiz.id, sheetId: row.id),
                                ),
                              ),
                              child: const Text('View sheet'),
                            ),
                            TextButton(
                              style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48))),
                              onPressed: () => _remove(context, row.id),
                              child: Text('Remove scan', style: TextStyle(color: p.red)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              Text(
                'Remove scan deletes the score and photo. You can scan the paper sheet again.',
                style: sheetText(12, color: p.muted),
              ),
            ],
          ),
        );
      },
    ),
  );

  Future<void> _remove(BuildContext context, int sheetId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this scan?'),
        content: const Text('Its answers, score and photo are deleted. You can scan the paper sheet again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await flow.removeMoved(sheetId);
  }
}
