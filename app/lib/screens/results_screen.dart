import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'student_sheet_screen.dart';

/// Results export one class at a time: opens the only class with sheets, or asks which of [classes].
Future<void> openResultsToExport(BuildContext context, int quizId, List<ClassProgress> classes) async {
  final nav = Navigator.of(context);
  final classListId = classes.length == 1
      ? classes.single.id
      : await showDialog<int>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Export which class?'),
            children: [
              for (final c in classes)
                SimpleDialogOption(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  onPressed: () => Navigator.pop(context, c.id),
                  child: Text(c.name),
                ),
            ],
          ),
        );
  if (classListId != null) {
    nav.push(MaterialPageRoute(builder: (_) => ResultsScreen(quizId: quizId, classListId: classListId)));
  }
}

/// The class's gradebook for one quiz, and Save as CSV.
class ResultsScreen extends ConsumerWidget {
  const ResultsScreen({super.key, required this.quizId, required this.classListId});

  final int quizId;
  final int classListId;

  Future<void> _save(BuildContext context, WidgetRef ref, Quiz quiz, ClassList list, List<SheetView> sheets) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}, ${list.name}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      await ref.read(shareCsvProvider)(resultsCsv(sheets, templateOf(quiz)), '$name.csv');
      messenger.showSnackBar(const SnackBar(content: Text('Saved as CSV')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save the CSV: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(quizId))!;
        return (quiz, await db.getClassList(classListId), await sheetViews(db, quiz, classListId: classListId));
      },
      builder: (context, (Quiz, ClassList, List<SheetView>) data) {
        final (quiz, list, sheets) = data;
        final st = classStats(sheets, quiz.passPercent);
        return TitledPage(
          title: quiz.name,
          subtitle: '${list.name}, ${plural(sheets.length, 'sheet')}',
          body: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (st.counted > 0) ClassSummary(st, passPercent: quiz.passPercent),
              RuledList(rows: [for (final s in byName(sheets)) _row(context, s, quiz.passPercent)]),
            ]),
          ),
          bottom: FilledButton(
            onPressed: sheets.isEmpty ? null : () => _save(context, ref, quiz, list, sheets),
            child: const Text('Save as CSV'),
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, SheetView s, int passPercent) {
    final score = s.score, percent = s.percent;
    return RuledRow(
      title: Text(s.name),
      subtitle: Text(s.studentId.isEmpty ? 'No Student ID' : s.studentId),
      trailing: score == null
          ? const Highlight(child: Text('needs review'))
          : Text(
              '${fmtNum(score)}/${fmtNum(s.grade!.maxScore)}',
              style: sheetText(15, weight: FontWeight.w800, color: percent != null && percent < passPercent ? context.palette.red : context.palette.ink),
            ),
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: quizId, sheetId: s.row.id))),
    );
  }
}
