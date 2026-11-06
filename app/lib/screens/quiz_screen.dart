import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../sheet/pdf.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/delete_quiz_sheet.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/quiz_form.dart';
import '../widgets/quiz_options_sheet.dart';
import '../widgets/ruled.dart';
import '../widgets/sheet_preview.dart';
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

  /// The class Scan goes to when the teacher picked another than the suggested one.
  int? _scanClass;

  /// Today or the date, the number of items, and the choices.
  static List<(IconData, String, String)> _chips(Quiz quiz, int questions) {
    final date = quiz.quizDate;
    final now = DateTime.now();
    final today = date != null && date.year == now.year && date.month == now.month && date.day == now.day;
    final sections = (specOf(quiz)?['sections'] as List?)?.map((s) => (s as Map).cast<String, dynamic>()).toList();
    final choices = sections == null ? null : sections.length == 1 ? sectionLabel(sections.single).replaceAll(' to ', '–') : sectionsLine(sections);
    return [
      if (date != null) (Icons.calendar_today_outlined, today ? 'Today' : dayLabel(date), today ? 'Today' : dayLabel(date)),
      (Icons.format_list_bulleted, plural(questions, 'item'), plural(questions, 'question')),
      if (choices != null) (Icons.spellcheck, choices, 'Choices ${choices.replaceAll('–', ' to ')}'),
    ];
  }

  Future<void> _changeClass(List<ClassProgress> classes, int current) => showPaperSheet(
        context,
        (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Text('Scan which class?', style: sheetText(20, weight: FontWeight.w800, color: context.palette.ink)),
          ),
          RuledList(rows: [
            for (final c in classes)
              RuledRow(
                title: Row(spacing: 8, children: [
                  ClassDot(c.list),
                  Expanded(child: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: context.palette.ink))),
                ]),
                trailing: c.id == current ? const Icon(Icons.check, size: 20) : null,
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _scanClass = c.id);
                },
              ),
          ]),
          const SizedBox(height: 16),
        ]),
      );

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

        final scanFocus = classes.where((c) => c.id == _scanClass).firstOrNull ?? focus;

        Widget heading(String text, double top, {Widget? trailing}) => Padding(
              padding: EdgeInsets.fromLTRB(18, top, 6, 0),
              child: Row(children: [
                Expanded(child: Text(text, style: sheetText(14, weight: FontWeight.w700, color: p.muted))),
                ?trailing,
              ]),
            );
        final chevron = Icon(Icons.chevron_right, size: 18, color: p.muted);
        final hardest = closerItems.isEmpty ? null : closerItems.reduce((a, b) => b.percent < a.percent ? b : a);
        final scanLabel = scanFocus == null ? 'Scan' : 'Scan ${scanFocus.name} sheets';

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(tooltip: 'Print answer sheets', icon: const Icon(Icons.print_outlined), onPressed: () => _print(quiz)),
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
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                      Text(quiz.name,
                          style: sheetText(30, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.6, height: 1.15)),
                      Wrap(spacing: 14, runSpacing: 4, children: [
                        for (final (icon, text, say) in _chips(quiz, q.questions))
                          Semantics(
                            label: say,
                            excludeSemantics: true,
                            child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
                              Icon(icon, size: 15, color: p.muted),
                              Text(text, style: sheetText(15, color: p.muted)),
                            ]),
                          ),
                      ]),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                    child: _Strip(
                      answerKey: hasKey ? 'Set' : 'Not set',
                      scanned: '$scanned/$total',
                      scannedSay: '$scanned of $total sheets scanned, $left still to scan',
                      toCheck: toCheck,
                      onKey: () => _open(KeyScreen(quizId: quiz.id)),
                      onCheck: checkClass == null ? null : () => _open(ResultsScreen(quizId: quiz.id, classListId: checkClass.id)),
                    ),
                  ),
                  if (!printed && sheets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: Text('Print one copy, then photocopy the rest.', style: sheetText(15, color: p.muted)),
                    ),
                  heading('Classes', 22,
                      trailing: editable
                          ? Tooltip(
                              message: 'Add a class',
                              child: TextButton.icon(
                              onPressed: () => _open(EditQuizScreen(quizId: quiz.id)),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add'),
                              style: TextButton.styleFrom(minimumSize: const Size(48, 48), tapTargetSize: MaterialTapTargetSize.padded),
                            ))
                          : null),
                  RuledList(rows: [
                    for (final c in classes)
                      () {
                        final has = q.hasSheets(c);
                        return RuledRow(
                          title: Row(spacing: 8, children: [
                            ClassDot(c.list),
                            Expanded(child: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink))),
                          ]),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(spacing: 10, children: [
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: c.total == 0 ? 0 : c.scanned / c.total,
                                  minHeight: 6,
                                  borderRadius: BorderRadius.circular(3),
                                  color: p.ink,
                                  backgroundColor: p.hairline,
                                  semanticsLabel: '${c.scanned} of ${c.total} scanned${c.toCheck > 0 ? ', ${c.toCheck} to check' : ''}',
                                ),
                              ),
                              ExcludeSemantics(child: Text('${c.scanned}/${c.total}', style: sheetText(13, weight: FontWeight.w700, color: p.muted))),
                            ]),
                          ),
                          trailing: !has
                              ? Text('Not started', style: sheetText(13, weight: FontWeight.w700, color: p.muted))
                              : Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
                                  if (c.toCheck > 0)
                                    Semantics(
                                      label: '${plural(c.toCheck, 'sheet')} to check',
                                      excludeSemantics: true,
                                      child: Tooltip(
                                        message: '${plural(c.toCheck, 'sheet')} to check',
                                        excludeFromSemantics: true,
                                        child: Highlight(
                                          child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                                            const Icon(Icons.flag_outlined, size: 14),
                                            Text('${c.toCheck}', style: sheetText(12, weight: FontWeight.w800)),
                                          ]),
                                        ),
                                      ),
                                    ),
                                  chevron,
                                ]),
                          onTap: has ? () => _open(ResultsScreen(quizId: quiz.id, classListId: c.id)) : () => scan(c.id),
                        );
                      }(),
                  ]),
                  if (hardest != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                      child: Material(
                        color: p.soft,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: MergeSemantics(
                          child: InkWell(
                            onTap: () => _open(ItemAnalysisScreen(quizId: quiz.id, classListId: closerClass!)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(spacing: 12, children: [
                                Icon(Icons.bar_chart, size: 22, color: p.ink),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(hardest.right == hardest.counted ? 'No question was missed' : 'Hardest: Q${hardest.label.replaceAll('.', '')}',
                                        style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                                    if (hardest.right != hardest.counted)
                                      Text('${hardest.right} of ${hardest.counted} right', style: sheetText(13, color: p.muted)),
                                  ]),
                                ),
                                chevron,
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (sheets.isEmpty) Padding(padding: const EdgeInsets.all(18), child: SheetPreview(templateOf(quiz))),
                ]),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                // Scanning needs a key: until it is set, that comes first.
                child: !hasKey
                    ? FilledButton(
                        style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                        onPressed: () => _open(KeyScreen(quizId: quiz.id)),
                        child: const Text('Answer key'),
                      )
                    : scanFocus == null
                        ? FilledButton(
                            style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                            onPressed: () => scan(),
                            child: const Text('Scan'),
                          )
                        : Row(spacing: 12, children: [
                            Expanded(
                              child: Semantics(
                                button: classes.length > 1,
                                label: 'Class to scan: ${scanFocus.name}${classes.length > 1 ? '. Change class' : ''}',
                                excludeSemantics: true,
                                child: InkWell(
                                  onTap: classes.length > 1 ? () => _changeClass(classes, scanFocus.id) : null,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(minHeight: 56),
                                    child: Row(spacing: 10, children: [
                                      ClassDot(scanFocus.list, size: 12),
                                      Expanded(
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                                          Text('Scanning', style: sheetText(12, color: p.muted)),
                                          Text(scanFocus.name,
                                              maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                                        ]),
                                      ),
                                      if (classes.length > 1) Icon(Icons.expand_more, size: 20, color: p.muted),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                            IconButton.filled(
                              tooltip: scanLabel,
                              iconSize: 26,
                              style: IconButton.styleFrom(fixedSize: const Size(56, 56)),
                              icon: const Icon(Icons.document_scanner_outlined),
                              onPressed: () => scan(scanFocus.id),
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

/// Answer key (opens it), Scanned, and To check (opens the results with sheets to check), side by side.
class _Strip extends StatelessWidget {
  const _Strip({
    required this.answerKey,
    required this.scanned,
    required this.scannedSay,
    required this.toCheck,
    required this.onKey,
    required this.onCheck,
  });

  final String answerKey, scanned, scannedSay;
  final int toCheck;
  final VoidCallback onKey;
  final VoidCallback? onCheck;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget cell(IconData icon, String value, String label, String say, {VoidCallback? onTap, bool opens = false}) => MergeSemantics(
          child: Semantics(
            label: say,
            excludeSemantics: true,
            button: onTap != null,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                  Text(label, style: sheetText(12, color: p.muted)),
                  Row(spacing: 6, children: [
                    Icon(icon, size: 18, color: p.ink),
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: sheetText(22, weight: FontWeight.w800, color: p.ink)))),
                    if (opens) Icon(Icons.chevron_right, size: 15, color: p.muted),
                  ]),
                ]),
              ),
            ),
          ),
        );
    final line = VerticalDivider(width: 1, thickness: 1, color: p.hairline);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: cell(Icons.vpn_key_outlined, answerKey, 'Answer key', 'Answer key: $answerKey', onTap: onKey, opens: true)),
          line,
          Expanded(child: cell(Icons.document_scanner_outlined, scanned, 'Scanned', scannedSay)),
          line,
          Expanded(
              child: cell(Icons.flag_outlined, '$toCheck', 'To check', '${plural(toCheck, 'sheet')} to check', onTap: onCheck, opens: onCheck != null)),
        ]),
      ),
    );
  }
}
