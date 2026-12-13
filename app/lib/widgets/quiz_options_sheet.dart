import 'package:flutter/material.dart';

import '../data/quiz_data.dart';
import '../theme.dart';
import 'icon_count.dart';
import 'ruled.dart';
import 'board_icons.dart';

const quizOptionsLabel = 'Quiz options';

/// What else can be done to a quiz. Each action closes the sheet first. A null action is not offered.
class QuizOptionsSheet extends StatelessWidget {
  const QuizOptionsSheet({
    super.key,
    required this.summary,
    this.onEdit,
    this.onDuplicate,
    this.onRetake,
    this.onExport,
    required this.onPrint,
    required this.onDelete,
  });

  final QuizSummary summary;
  final VoidCallback? onEdit, onDuplicate, onRetake, onExport;
  final VoidCallback onPrint, onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = summary;
    final total = q.classes.fold(0, (n, c) => n + c.total);
    final left = q.classes.fold(0, (n, c) => n + c.left);
    final n = q.own.length;

    Widget row(IconData icon, String title, VoidCallback onTap, {String? subtitle, String? say, Color? color, BoardIcon? board}) {
      final c = color ?? p.ink;
      return RuledRow(
        gap: 14,
        vertical: 14,
        leading: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color == null ? p.soft : p.dangerSoft, borderRadius: BorderRadius.circular(12)),
          child: board != null ? board(size: 20, color: c) : Icon(icon, size: 20, color: c),
        ),
        title: Text(title, semanticsLabel: say, style: sheetText(17, weight: FontWeight.w700, color: c)),
        subtitle: subtitle == null ? null : Text(subtitle, style: sheetText(12, color: color ?? p.muted)),
        onTap: () {
          Navigator.pop(context);
          onTap();
        },
      );
    }

    final scanned = q.classes.fold(0, (n, c) => n + c.scanned);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 0, 12, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              Text(q.quiz.name, style: sheetText(20, weight: FontWeight.w800, color: p.ink)),
              Row(spacing: 12, children: [
                IconCount(BoardIcons.list, '${q.questions}', label: plural(q.questions, 'question'), iconSize: 16, textSize: 14),
                if (total > 0) IconCount(BoardIcons.scan, '$scanned/$total', label: '$scanned of $total sheets scanned${q.classes.fold(0, (n, c) => n + c.typed) > 0 ? ', ${q.classes.fold(0, (n, c) => n + c.typed)} typed' : ''}', iconSize: 16, textSize: 14),
              ]),
            ]),
          ),
          IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
      ),
      RuledList(rows: [
        if (onEdit case final edit?)
          row(Icons.edit_outlined, 'Edit quiz', edit, say: 'Edit quiz, questions and key', board: BoardIcons.pencil),
        row(Icons.print_outlined, 'Print sheets', onPrint, board: BoardIcons.printer,
            say: left == 0 ? null : 'Print sheets, ${plural(left, 'student has', 'students have')} not handed one in'),
        if (onDuplicate case final duplicate?)
          row(Icons.copy_outlined, 'Duplicate', duplicate, board: BoardIcons.copy, say: 'Duplicate for another class, copies the questions and the key'),
        if (onRetake case final retake?)
          row(Icons.replay, q.quiz.retakeOf == null ? 'Make a retake quiz' : 'Make another retake quiz', retake,
              board: BoardIcons.retake, subtitle: 'New questions or key, same students. Scores count as tries.'),
        if (onExport case final export?) row(Icons.file_download_outlined, 'Export results', export, board: BoardIcons.export),
        row(Icons.delete_outline, 'Delete quiz', onDelete, board: BoardIcons.trash,
            subtitle: n == 0 ? null : 'Removes ${plural(n, 'scanned sheet')}', color: p.red),
      ]),
      const SizedBox(height: 26),
    ]);
  }
}
