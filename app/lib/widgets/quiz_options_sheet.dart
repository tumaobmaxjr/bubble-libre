import 'package:flutter/material.dart';

import '../data/quiz_data.dart';
import '../theme.dart';
import 'ruled.dart';

const quizOptionsLabel = 'Quiz options: edit, print again, duplicate, export, delete';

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

    Widget row(IconData icon, String title, VoidCallback onTap, {String? subtitle, Widget? trailing, Color? color}) => RuledRow(
          leading: Icon(icon, size: 22, color: color ?? p.ink),
          title: Text(title, style: sheetText(17, weight: FontWeight.w700, color: color ?? p.ink)),
          subtitle: subtitle == null ? null : Text(subtitle, style: sheetText(12, color: color ?? p.muted)),
          trailing: trailing,
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
          Text(q.quiz.name, style: sheetText(20, weight: FontWeight.w800, color: p.ink)),
          Text(
              total == 0
                  ? plural(q.questions, 'question')
                  : '${plural(q.questions, 'question')} · ${q.classes.fold(0, (n, c) => n + c.scanned)} of $total sheets scanned',
              style: sheetText(13, color: p.muted)),
        ]),
      ),
      RuledList(rows: [
        if (onEdit case final edit?) row(Icons.edit_outlined, 'Edit quiz, questions and key', edit, trailing: chevron),
        row(Icons.print_outlined, q.quiz.printedAt == null ? 'Print answer sheets' : 'Print answer sheets again', onPrint,
            subtitle: left == 0 ? null : '${plural(left, 'student has', 'students have')} not handed one in'),
        if (onDuplicate case final duplicate?)
          row(Icons.copy_outlined, 'Duplicate for another class', duplicate, subtitle: 'Copies the questions and the key'),
        if (onExport case final export?) row(Icons.file_download_outlined, 'Export results', export, trailing: chevron),
        row(Icons.delete_outline, 'Delete quiz', onDelete,
            subtitle: n == 0 ? null : 'Also deletes its ${plural(n, 'scanned sheet')}', color: p.red),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ),
    ]);
  }
}
