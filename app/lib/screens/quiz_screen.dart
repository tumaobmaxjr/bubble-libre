import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../sheet/pdf.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/delete_quiz_sheet.dart';
import '../widgets/page.dart';
import '../widgets/quiz_form.dart';
import '../widgets/quiz_options_sheet.dart';
import '../widgets/ruled.dart';
import '../widgets/sheet_preview.dart';
import 'check_screen.dart';
import 'edit_quiz_screen.dart';
import 'item_analysis_screen.dart';
import 'key_screen.dart';
import 'results_screen.dart';
import 'scan_screen.dart';

/// Prints the sheet; a failed print is said on [messenger].
Future<void> printQuiz(WidgetRef ref, ScaffoldMessengerState messenger, Quiz quiz) async {
  try {
    final pdf = await sheetPdf(templateOf(quiz));
    // Locked before the OS print dialog: whatever it returns, the sheet may have reached a printer.
    await ref.read(dbProvider).markPrinted(quiz.id);
    await ref.read(printPdfProvider)(pdf, quiz.name);
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('Could not print. Try again.')));
  }
}

/// One quiz: how far its scanning has got, its classes, and what to do next.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, required this.quizId});

  final int quizId;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  void _open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _print(Quiz quiz) => printQuiz(ref, ScaffoldMessenger.of(context), quiz);

  /// The copy exists only once its form is saved, which lands on it, not back on the quiz it came from.
  /// Leaving the form any other way removes it again: "Nothing changes until you save".
  Future<void> _duplicate(Quiz quiz) async {
    final nav = Navigator.of(context);
    final db = ref.read(dbProvider);
    final copy = await db.duplicateQuiz(quiz.id, name: '${quiz.name} (copy)');
    final saved = await nav.push<bool>(MaterialPageRoute(builder: (_) => EditQuizScreen(quizId: copy)));
    if (saved == true) {
      nav.pushReplacement(MaterialPageRoute(builder: (_) => QuizScreen(quizId: copy)));
    } else {
      await db.deleteQuiz(copy);
    }
  }

  static String _line(Quiz quiz, int questions) {
    final date = quiz.quizDate;
    final now = DateTime.now();
    final today = date != null && date.year == now.year && date.month == now.month && date.day == now.day;
    final sections = (specOf(quiz)?['sections'] as List?)?.map((s) => (s as Map).cast<String, dynamic>()).toList();
    return [
      if (date != null) today ? 'Today' : dayLabel(date),
      plural(questions, 'question'),
      if (sections != null) sections.length == 1 ? 'choices ${sectionLabel(sections.single)}' : sectionsLine(sections),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Live<QuizSummary?>(
      load: (db) async {
        final quiz = await db.getQuiz(widget.quizId);
        return quiz == null ? null : (await quizSummaries(db, only: quiz)).single;
      },
      builder: (context, q) {
        if (q == null) return const Scaffold();
        final quiz = q.quiz;
        final p = context.palette;
        final printed = quiz.printedAt != null;
        final hasKey = quiz.keyJson != null;
        final editable = specOf(quiz) != null;
        final sheets = q.sheets;
        final classes = q.classes;

        final scanned = classes.fold(0, (n, c) => n + c.scanned);
        final total = classes.fold(0, (n, c) => n + c.total);
        final left = classes.fold(0, (n, c) => n + c.left);
        final toCheck = classes.fold(0, (n, c) => n + c.toCheck);

        final latestClass = latestSheet(sheets)?.classListId;
        final focus = classToGoOn(q) ?? classes.where((c) => c.id == latestClass).firstOrNull ?? classes.firstOrNull;
        final checkClass = focus != null && focus.toCheck > 0 ? focus : classes.where((c) => c.toCheck > 0).firstOrNull;

        List<SheetView> ofClass(int id) => [for (final s in sheets) if (s.row.classListId == id) s];
        void scan([int? classListId]) => _open(ScanScreen(quizId: quiz.id, classListId: classListId));
        final scored = [for (final s in sheets) if (s.score != null) s];
        // The footer's class while it has scores: it may be one that has only just started.
        final closerClass = scored.isEmpty
            ? null
            : scored.any((s) => s.row.classListId == focus?.id)
                ? focus!.id
                : latestSheet(scored)!.classListId;
        // Empty when nothing is scored, as with only rating scales or grids.
        final closerItems = closerClass == null ? const <ItemStat>[] : itemAnalysis(ofClass(closerClass), templateOf(quiz));

        // Sheets can be scanned from copies of an unprinted quiz: then Print is not the next step.
        final (nextLabel, nextTap) = !printed && sheets.isEmpty
            ? ('Print', () => _print(quiz))
            : !hasKey
                ? ('Answer key', () => _open(KeyScreen(quizId: quiz.id)))
                : (focus == null ? 'Scan' : 'Scan ${focus.name}', () => scan(focus?.id));

        Widget heading(String text, double top) => Padding(
              padding: EdgeInsets.fromLTRB(18, top, 18, 6),
              child: Text(text, style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
            );
        final chevron = Icon(Icons.chevron_right, size: 18, color: p.muted);

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: quizOptionsLabel,
                icon: const Icon(Icons.more_horiz),
                onPressed: () => showPaperSheet(
                  context,
                  (_) => QuizOptionsSheet(
                    summary: q,
                    onEdit: editable ? () => _open(EditQuizScreen(quizId: quiz.id)) : null,
                    onPrint: () => _print(quiz),
                    onDuplicate: editable ? () => _duplicate(quiz) : null,
                    onExport: sheets.isEmpty
                        ? null
                        : () => openResultsToExport(this.context, quiz.id, [for (final c in classes) if (q.hasSheets(c)) c]),
                    onDelete: () => showDeleteQuizSheet(this.context, quiz.id),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: ListView(padding: const EdgeInsets.only(bottom: 18), children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                      Text('QUIZ',
                          semanticsLabel: 'Quiz',
                          style: sheetText(13, weight: FontWeight.w700, color: p.muted).copyWith(letterSpacing: 0.78)),
                      Text(quiz.name,
                          style: sheetText(30, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.6, height: 1.15)),
                      Text(_line(quiz, q.questions), style: sheetText(15, color: p.muted)),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 20, 18, 0),
                    child: _Strip(
                      sheets: printed ? 'Printed' : 'Not yet',
                      answerKey: hasKey ? 'Set' : 'Not set',
                      scanned: '$scanned / $total',
                      onKey: () => _open(KeyScreen(quizId: quiz.id)),
                    ),
                  ),
                  if (total > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
                        LinearProgressIndicator(
                          value: scanned / total,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          color: p.ink,
                          backgroundColor: p.hairline,
                          semanticsLabel: '$scanned of $total sheets scanned, $left still to scan',
                        ),
                        Wrap(alignment: WrapAlignment.spaceBetween, children: [
                          if (left > 0) Text('${plural(left, 'sheet')} left to scan', style: sheetText(12, color: p.muted)),
                          if (toCheck > 0) Text('$toCheck ${toCheck == 1 ? 'needs' : 'need'} a check', style: sheetText(12, color: p.muted)),
                        ]),
                      ]),
                    ),
                  if (!printed && sheets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: Text('Print one copy, then photocopy the rest.', style: sheetText(15, color: p.muted)),
                    ),
                  heading('Classes taking it', 22),
                  RuledList(rows: [
                    for (final c in classes)
                      () {
                        final has = q.hasSheets(c);
                        final mps = classStats(ofClass(c.id), quiz.passPercent).mps;
                        return RuledRow(
                          title: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                          subtitle: Text(!has
                              ? 'No sheets scanned yet'
                              : '${c.scanned} of ${c.total} scanned${c.toCheck > 0 ? ' · ${c.toCheck} to check' : ''}'),
                          trailing: !has
                              ? Text('—', style: sheetText(13, weight: FontWeight.w700, color: p.muted))
                              : Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
                                  if (mps != null) AverageText(mps, passPercent: quiz.passPercent),
                                  chevron,
                                ]),
                          onTap: has ? () => _open(ResultsScreen(quizId: quiz.id, classListId: c.id)) : () => scan(c.id),
                        );
                      }(),
                  ]),
                  if (editable)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton(
                          onPressed: () => _open(EditQuizScreen(quizId: quiz.id)),
                          child: const Text('Add a class'),
                        ),
                      ),
                    ),
                  if (closerItems.isNotEmpty) ...[
                    heading('Look closer', 24),
                    RuledList(rows: [
                      RuledRow(
                        title: Text('Which questions were hard', style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                        subtitle: Text(hardestLine(closerItems)),
                        trailing: chevron,
                        onTap: () => _open(ItemAnalysisScreen(quizId: quiz.id, classListId: closerClass!)),
                      ),
                    ]),
                  ],
                  if (sheets.isEmpty) Padding(padding: const EdgeInsets.all(18), child: SheetPreview(templateOf(quiz))),
                ]),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                child: Row(spacing: 10, children: [
                  if (checkClass != null)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 56), padding: const EdgeInsets.symmetric(horizontal: 20)),
                      onPressed: () => _open(CheckScreen(quizId: quiz.id, classListId: checkClass.id)),
                      child: Text('Check ${checkClass.toCheck}'),
                    ),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                      onPressed: nextTap,
                      child: Text(nextLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Sheets, Answer key (opens it) and Scanned, side by side.
class _Strip extends StatelessWidget {
  const _Strip({required this.sheets, required this.answerKey, required this.scanned, required this.onKey});

  final String sheets, answerKey, scanned;
  final VoidCallback onKey;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget cell(String label, String value, {bool opens = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
            Text(label, style: sheetText(12, color: p.muted)),
            Row(spacing: 4, children: [
              Flexible(child: Text(value, style: sheetText(17, weight: FontWeight.w800, color: p.ink))),
              if (opens) Icon(Icons.chevron_right, size: 15, color: p.muted),
            ]),
          ]),
        );
    final line = VerticalDivider(width: 1, thickness: 1, color: p.hairline);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: MergeSemantics(child: cell('Sheets', sheets))),
          line,
          Expanded(child: MergeSemantics(child: InkWell(onTap: onKey, child: cell('Answer key', answerKey, opens: true)))),
          line,
          Expanded(child: MergeSemantics(child: cell('Scanned', scanned))),
        ]),
      ),
    );
  }
}
