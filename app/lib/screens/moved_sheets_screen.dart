import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/ruled.dart';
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
        Widget group(String heading, String movedFrom, double top) {
          final mine = [for (final r in rows) if ((r.$1.movedFrom == 'quiz') == (movedFrom == 'quiz')) r];
          if (mine.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, top, gutter, 8),
              child: Text(heading, style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
            ),
            RuledList(rows: [
              for (final (row, quiz, list, student) in mine)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 13),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(student?.name ?? 'Sheet not matched', style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                    Padding(padding: const EdgeInsets.only(top: 3), child: Text('Saved to ${quiz.name}', style: sheetText(14, color: p.ink))),
                    if (list != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(spacing: 6, children: [
                          ClassDot(list),
                          Flexible(child: Text(list.name, style: sheetText(13, color: p.muted))),
                        ]),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(spacing: 8, children: [
                        Expanded(
                          child: OutlinedButton(
                            style: _button(p.muted),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: quiz.id, sheetId: row.id)),
                            ),
                            child: const Text('View sheet'),
                          ),
                        ),
                        Expanded(
                          child: OutlinedButton(
                            style: _button(p.red).copyWith(foregroundColor: WidgetStatePropertyAll(p.red)),
                            onPressed: () => _remove(context, row.id),
                            child: const Text('Remove scan'),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
            ]),
          ]);
        }

        // At big text a pinned footnote would eat the screen, so it scrolls with the list instead.
        final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final footnote = Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
          child: Text(
            'Remove scan deletes the score and photo. You can scan the paper sheet again.',
            style: sheetText(13, color: p.muted).copyWith(height: 1.4),
          ),
        );
        return TitledPage(
          title: '${plural(rows.length, 'sheet')} moved',
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
                child: Text(
                  "These didn't belong to ${[?from?.name, ?fromClass?.name].join(', ')}, so they were saved where they belong.",
                  style: sheetText(15, color: p.muted).copyWith(height: 1.4),
                ),
              ),
              group('Another quiz', 'quiz', 8),
              group('Another class, same quiz', 'class', 18),
              if (big) footnote,
            ],
          ),
          bottom: big ? null : Text(
            'Remove scan deletes the score and photo. You can scan the paper sheet again.',
            style: sheetText(13, color: p.muted).copyWith(height: 1.4),
          ),
        );
      },
    ),
  );

  /// 44 drawn, the tap area padded to 48.
  ButtonStyle _button(Color border) => OutlinedButton.styleFrom(
    side: BorderSide(color: border),
    minimumSize: const Size(0, 44),
    tapTargetSize: MaterialTapTargetSize.padded,
    textStyle: sheetText(15, weight: FontWeight.w700),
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
