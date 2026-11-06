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
    this.onExport,
    required this.onPrint,
    required this.onDelete,
  });

  final QuizSummary summary;
  final VoidCallback? onEdit, onDuplicate, onExport;
  final VoidCallback onPrint, onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = summary;
    final total = q.classes.fold(0, (n, c) => n + c.total);
    final left = q.classes.fold(0, (n, c) => n + c.left);
    final n = q.sheets.length;
    final chevron = Icon(Icons.chevron_right, size: 18, color: p.muted);

    Widget row(IconData icon, String title, VoidCallback onTap,
            {String? subtitle, String? say, Widget? trailing, Color? color, BoardIcon? board}) =>
        RuledRow(
          leading: board != null ? board(size: 22, color: color ?? p.ink) : Icon(icon, size: 22, color: color ?? p.ink),
          title: Text(title, semanticsLabel: say, style: sheetText(17, weight: FontWeight.w700, color: color ?? p.ink)),
          subtitle: subtitle == null ? null : Text(subtitle, style: sheetText(12, color: color ?? p.muted)),
          trailing: trailing,
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
        );

    final scanned = q.classes.fold(0, (n, c) => n + c.scanned);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 0, 6, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              Text(q.quiz.name, style: sheetText(20, weight: FontWeight.w800, color: p.ink)),
              Row(spacing: 14, children: [
                IconCount(BoardIcons.list, '${q.questions}', label: plural(q.questions, 'question')),
                if (total > 0) IconCount(BoardIcons.scan, '$scanned/$total', label: '$scanned of $total sheets scanned'),
              ]),
            ]),
          ),
          IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
      ),
      RuledList(rows: [
        if (onEdit case final edit?)
          row(Icons.edit_outlined, 'Edit quiz', edit, say: 'Edit quiz, questions and key', trailing: chevron),
        row(Icons.print_outlined, 'Print sheets', onPrint,
            say: left == 0 ? null : 'Print sheets, ${plural(left, 'student has', 'students have')} not handed one in'),
        if (onDuplicate case final duplicate?)
          row(Icons.copy_outlined, 'Duplicate', duplicate, say: 'Duplicate for another class, copies the questions and the key'),
        if (onExport case final export?) row(Icons.file_download_outlined, 'Export results', export, trailing: chevron, board: BoardIcons.export),
        row(Icons.delete_outline, 'Delete quiz', onDelete,
            subtitle: n == 0 ? null : 'Removes ${plural(n, 'scanned sheet')}', color: p.red),
      ]),
      const SizedBox(height: 16),
    ]);
  }
}
