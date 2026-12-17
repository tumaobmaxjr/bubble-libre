
import 'package:flutter/material.dart';
import '../data/tries.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../sheet/pdf.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/class_picker_sheet.dart';
import '../widgets/delete_quiz_sheet.dart';
import '../widgets/page.dart';
import '../widgets/quiz_form.dart';
import '../widgets/quiz_options_sheet.dart';
import '../widgets/retake_rule_sheet.dart';
import '../widgets/ruled.dart';
import '../widgets/sheet_preview.dart';
import 'class_list_screen.dart';
import 'edit_quiz_screen.dart';
import 'item_analysis_screen.dart';
import 'key_screen.dart';
import 'new_quiz_screen.dart';
import 'results_screen.dart';
import 'scan_screen.dart';
import '../widgets/board_icons.dart';
import '../widgets/status_pill.dart';

/// The newest print of each quiz: a job can wait at the printer for minutes while the quiz is printed again.
final _newestPrint = <int, Object>{};

/// Quizzes whose PDF is being made now.
final _making = <int>{};

/// Prints the answer sheet, or the [keySheet] the teacher shades; a failed print is said on [messenger]. Both lock the
/// layout, as a key sheet of an older one would be read wrong, but only the answer sheet makes the quiz printed.
Future<void> printQuiz(WidgetRef ref, ScaffoldMessengerState messenger, Quiz quiz, {required NavigatorState navigator, bool keySheet = false}) async {
  final db = ref.read(dbProvider), print = ref.read(printPdfProvider); // the screen may be gone after the dialog
  if (!_making.add(quiz.id)) return; // a second tap while the sheets are made
  final job = _newestPrint[quiz.id] = Object();
  try {
    final ids = await db.classesOf(quiz.id);
    final classes = [for (final c in await db.allClassLists()) if (ids.contains(c.id)) (c.name, classColor(c).toARGB32() & 0xFFFFFF)];
    final pdf = await sheetsPdf(await sheetsOf(db, quiz), keySheet: keySheet,
        info: SheetInfo(date: quizDay(quiz), classes: classes, instructions: specOf(quiz)?['instructions'] as String? ?? ''));
    final now = await db.getQuiz(quiz.id), first = (keySheet ? now?.keySheetAt : now?.printedAt) == null;
    // Locked before the OS print dialog: whatever it returns, the sheet may have reached a printer.
    await (keySheet ? db.markKeySheet(quiz.id) : db.markPrinted(quiz.id));
    _making.remove(quiz.id);
    final done = await print(pdf, keySheet ? '${quiz.name} key sheet' : quiz.name);
    bool newest() => identical(_newestPrint[quiz.id], job);
    if (done || !first || !newest() || !navigator.mounted) return;
    // a job stopped halfway is "cancelled" too: only the teacher knows if paper came out
    final none = await showDialog<bool>(
      context: navigator.context,
      builder: (context) => AlertDialog(
        title: const Text('Did any sheets print?'),
        content: Text('If no sheet of ${quiz.name} printed, you can still change its questions and layout.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Yes')),
        ],
      ),
    );
    if (none == true && newest()) await (keySheet ? db.unmarkKeySheet(quiz.id) : db.unmarkPrinted(quiz.id));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('Could not print. Try again.')));
  } finally {
    _making.remove(quiz.id);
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

  void _print(Quiz quiz) => printQuiz(ref, ScaffoldMessenger.of(context), quiz, navigator: Navigator.of(context));

  /// The copy exists only once its New quiz form is saved.
  void _duplicate(Quiz quiz) => _open(NewQuizScreen(from: quiz));

  /// A retake quiz of the original: its rule is asked first, and Back makes nothing. The quiz exists only once its form is saved.
  Future<void> _makeRetake(Quiz quiz) async {
    final db = ref.read(dbProvider);
    try {
      if (!await ensureRetakeRule(context, db, quiz, action: 'Make retake quiz')) return;
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't do that. Try again.")));
      return;
    }
    if (mounted) _open(NewQuizScreen(from: quiz, retake: true));
  }

  /// The class Scan goes to when the teacher picked another than the suggested one.
  int? _scanClass;

  /// Today or the date, the number of items, and the choices.
  static List<(BoardIcon, String, String)> _chips(Quiz quiz, int questions) {
    final date = quiz.quizDate;
    final now = DateTime.now();
    final today = date != null && date.year == now.year && date.month == now.month && date.day == now.day;
    final sections = (specOf(quiz)?['sections'] as List?)?.map((s) => (s as Map).cast<String, dynamic>()).toList();
    final choices = sections == null ? null : sections.length == 1 ? sectionLabel(sections.single).replaceAll(' to ', '–') : sectionsLine(sections);
    return [
      if (date != null) (BoardIcons.calendar, today ? 'Today' : dayLabel(date), today ? 'Today' : dayLabel(date)),
      (BoardIcons.list, plural(questions, 'item'), plural(questions, 'question')),
      if (choices != null) (BoardIcons.choices, choices, 'Choices ${choices.replaceAll('–', ' to ')}'),
    ];
  }

  Future<void> _changeClass(List<ClassProgress> classes, int current) => showPaperSheet(
        context,
        (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
            child: Text('Scan which class?', style: sheetText(20, weight: FontWeight.w800, color: context.palette.ink)),
          ),
          RuledList(rows: [
            for (final c in classes)
              RuledRow(
                title: Row(spacing: 8, children: [
                  ClassDot(c.list),
                  Expanded(child: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: context.palette.ink))),
                ]),
                trailing: c.id == current ? BoardIcons.check(size: 20) : null,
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
        final keys = q.keys, hasKey = keys.missing.isEmpty;
        final editable = specOf(quiz) != null;
        final sheets = q.own;
        final scans = sheets.where((s) => !s.typed).length;
        final classes = q.classes;

        final scanned = classes.fold(0, (n, c) => n + c.scanned);
        final total = classes.fold(0, (n, c) => n + c.total);
        final left = classes.fold(0, (n, c) => n + c.left);
        final typed = classes.fold(0, (n, c) => n + c.typed);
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
                : (latestSheet(scored) ?? scored.first.row).classListId;
        // Empty when nothing is scored, as with only rating scales or grids.
        final closer = closerClass == null ? null : hardestOfSets(itemAnalysisBySet(keys, ofClass(closerClass), templateOf(quiz)));

        final scanFocus = classes.where((c) => c.id == _scanClass).firstOrNull ?? focus;

        Widget heading(String text, double top, {Widget? trailing}) => Padding(
              padding: EdgeInsets.fromLTRB(gutter, top, 6, 0),
              child: Row(children: [
                Expanded(child: Text(text, style: sheetText(14, weight: FontWeight.w700, color: p.muted))),
                ?trailing,
              ]),
            );
        final chevron = BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2);
        final hardest = closer?.item;
        final scanLabel = scanFocus == null ? 'Scan' : 'Scan ${scanFocus.name} sheets';

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(tooltip: 'Print answer sheets', icon: BoardIcons.printer(), onPressed: () => _print(quiz)),
              IconButton(
                tooltip: quizOptionsLabel,
                icon: BoardIcons.more(),
                onPressed: () => showPaperSheet(
                  context,
                  (_) => QuizOptionsSheet(
                    summary: q,
                    onEdit: editable ? () => _open(EditQuizScreen(quizId: quiz.id)) : null,
                    onPrint: () => _print(quiz),
                    onDuplicate: editable ? () => _duplicate(quiz) : null,
                    onRetake: editable ? () => _makeRetake(quiz) : null,
                    onExport: sheets.isEmpty
                        ? null
                        : () => openResultsToExport(this.context, quiz.id, [for (final c in classes) if (q.hasSheets(c)) c]),
                    onDelete: () => showDeleteQuizSheet(this.context, quiz.id),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: ListView(padding: const EdgeInsets.only(bottom: 18), children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                      Text(quiz.name,
                          style: pageTitle(p.ink)),
                      Wrap(spacing: 14, runSpacing: 4, children: [
                        for (final (icon, text, say) in _chips(quiz, q.questions))
                          Semantics(
                            label: say,
                            excludeSemantics: true,
                            child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
                              icon(size: 16, color: p.muted),
                              Text(text, style: sheetText(14, color: p.muted)),
                            ]),
                          ),
                        if (q.retakeLine case final line?)
                          Text(line, style: sheetText(14, color: p.muted))
                        else if (classToGoOn(q) != null && sheets.isNotEmpty)
                          StatusPill('Scanning', icon: BoardIcons.halfCircle),
                      ]),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
                    child: _Strip(
                      answerKey: hasKey ? 'Key set' : keys.none ? 'No key yet' : '${keys.letters.length - keys.missing.length} of ${keys.letters.length} sets',
                      keyMissing: !hasKey,
                      // a retake quiz has no total of its own: its sheets are tries on the original
                      scanned: quiz.retakeOf != null ? '$scans' : '$scanned/$total',
                      scannedLabel: 'Scanned${typedSuffix(typed)}',
      scannedSay: quiz.retakeOf != null ? plural(scans, 'sheet') : '$scanned of $total sheets scanned${typed > 0 ? ', $typed typed' : ''}, $left still to scan',
                      toCheck: toCheck,
                      onKey: () => _open(KeyScreen(quizId: quiz.id)),
                      onCheck: checkClass == null ? null : () => _open(ResultsScreen(quizId: quiz.id, classListId: checkClass.id)),
                    ),
                  ),
                  if (!printed && sheets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
                      child: Text('Print one copy, then photocopy the rest.', style: sheetText(15, color: p.muted)),
                    ),
                  heading('Classes', 22,
                      trailing: editable
                          ? Tooltip(
                              message: 'Add a class',
                              child: TextButton.icon(
                              onPressed: () => showClassPicker(context, quiz),
                              icon: BoardIcons.plus(size: 18),
                              label: const Text('Add'),
                              style: TextButton.styleFrom(minimumSize: const Size(48, 48), tapTargetSize: MaterialTapTargetSize.padded),
                            ))
                          : null),
                  if (classes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      child: Text('No class yet', style: sheetText(15, weight: FontWeight.w700, color: p.muted)),
                    ),
                  RuledList(rows: [
                    for (final c in classes)
                      () {
                        final has = q.hasSheets(c);
                        // no sheets yet: the row goes to the camera for this class, or to the class while it has nobody
                        void start() {
                          if (c.noStudents) return _open(ClassListScreen(classListId: c.id));
                          setState(() => _scanClass = c.id);
                          scan(c.id);
                        }
                        final row = RuledRow(
                          gap: 12,
                          leading: ClassDot(c.list, size: 12),
                          title: Text(c.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
                          subtitle: !has
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(c.noStudents ? 'No students yet. Tap to add them.' : 'No sheets yet. Tap to scan.',
                                      style: sheetText(13, color: p.muted)),
                                )
                              : quiz.retakeOf != null ? null : Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(spacing: 10, children: [
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: c.total == 0 ? 0 : c.scanned / c.total,
                                  minHeight: 6,
                                  borderRadius: BorderRadius.circular(3),
                                  color: classColor(c.list),
                                  backgroundColor: p.hairline,
                                  semanticsLabel: '${c.scanned} of ${c.total} scanned${c.typed > 0 ? ', ${c.typed} typed' : ''}${c.toCheck > 0 ? ', ${c.toCheck} to check' : ''}',
                                ),
                              ),
                              ExcludeSemantics(child: Text('${c.scanned}/${c.total}${typedSuffix(c.typed)}', style: sheetText(12, color: p.muted))),
                            ]),
                          ),
                          trailing: !has
                              ? Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
                                  const StatusChip(Status.notScanned, text: 'Not started'),
                                  c.noStudents ? chevron : BoardIcons.scan(size: 17, color: p.muted, stroke: 2.2),
                                ])
                              : Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
                                  if (c.toCheck > 0)
                                    Semantics(
                                      label: '${plural(c.toCheck, 'sheet')} to check',
                                      excludeSemantics: true,
                                      child: Tooltip(
                                        message: '${plural(c.toCheck, 'sheet')} to check',
                                        excludeFromSemantics: true,
                                        child: ToCheckPill(c.toCheck),
                                      ),
                                    ),
                                  chevron,
                                ]),
                          onTap: has ? () => _open(ResultsScreen(quizId: quiz.id, classListId: c.id)) : start,
                        );
                        if (has || c.noStudents) return row;
                        return Semantics(button: true, label: '${c.name}, not started. Scan this class', excludeSemantics: true, onTap: start, child: row);
                      }(),
                  ]),
                  if (hardest != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
                      child: Material(
                        color: Colors.transparent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.outline)),
                        clipBehavior: Clip.antiAlias,
                        child: MergeSemantics(
                          child: InkWell(
                            onTap: () => _open(ItemAnalysisScreen(quizId: quiz.id, classListId: closerClass!, set: closer!.set)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(spacing: 12, children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
                                  child: BoardIcons.bars(size: 20, color: p.ink),
                                ),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(hardest.right == hardest.counted ? 'No question was missed' : 'Hardest: ${closer!.set == null ? '' : 'Set ${closer.set} '}Q${hardest.label.replaceAll('.', '')}',
                                        style: sheetText(16, weight: FontWeight.w700, color: p.ink)),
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
                  if (sheets.isEmpty) Padding(padding: const EdgeInsets.all(gutter), child: SheetPreview(
                      set: keys.sets.isEmpty ? null : 'A',
                      specKey: quiz.templateJson,
                      template: () => templateOf(quiz),
                      info: SheetInfo(date: quizDay(quiz), classes: [for (final c in classes) (c.name, classColor(c.list).toARGB32() & 0xFFFFFF)], instructions: specOf(quiz)?['instructions'] as String? ?? ''))),
                ]),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 26),
                // The key comes first, but a sheet may be scanned without one ("no score yet"), so a small scan button sits beside it (exam D15).
                child: !hasKey
                    ? Row(spacing: 12, children: [
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                            onPressed: () => _open(KeyScreen(quizId: quiz.id)),
                            child: const Text('Answer key'),
                          ),
                        ),
                        IconButton.filled(
                          tooltip: scanLabel,
                          style: IconButton.styleFrom(fixedSize: const Size(56, 56), foregroundColor: context.scanGlyph),
                          icon: BoardIcons.scan(size: 26, stroke: 2.2),
                          onPressed: () => scan(scanFocus?.id),
                        ),
                      ])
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
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: classes.length > 1 ? () => _changeClass(classes, scanFocus.id) : null,
                                  child: Container(
                                    constraints: const BoxConstraints(minHeight: 64),
                                    padding: const EdgeInsets.symmetric(horizontal: 14),
                                    decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(16)),
                                    child: Row(spacing: 10, children: [
                                      ClassDot(scanFocus.list, size: 14),
                                      Expanded(
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                                          Text('Scanning', style: sheetText(12, color: p.muted)),
                                          Text(scanFocus.name,
                                              maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(16, weight: FontWeight.w800, color: p.ink)),
                                        ]),
                                      ),
                                      if (classes.length > 1) BoardIcons.chevronDown(size: 18, color: p.muted),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                            IconButton.filled(
                              tooltip: scanLabel,
                              iconSize: 30,
                              style: IconButton.styleFrom(fixedSize: const Size(64, 64), foregroundColor: context.scanGlyph),
                              icon: BoardIcons.scan(size: 30, stroke: 2.2),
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
    this.keyMissing = false,
    required this.scanned,
    required this.scannedSay,
    required this.scannedLabel,
    required this.toCheck,
    required this.onKey,
    required this.onCheck,
  });

  final String answerKey, scanned, scannedSay, scannedLabel;
  final bool keyMissing;
  final int toCheck;
  final VoidCallback onKey;
  final VoidCallback? onCheck;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // icon and chevron on the first line, then the value, then the label
    Widget cell(BoardIcon icon, String value, String label, String say, {String? small, VoidCallback? onTap, bool opens = false, Color? color}) => MergeSemantics(
          child: Semantics(
            label: say,
            excludeSemantics: true,
            button: onTap != null,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    icon(size: 20, color: p.ink),
                    if (opens) BoardIcons.chevronRight(size: 14, color: p.muted, stroke: 2.4),
                  ]),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(text: value, children: [if (small != null) TextSpan(text: small, style: sheetText(14, color: p.muted))]),
                      style: sheetText(22, weight: FontWeight.w800, color: color ?? p.ink).copyWith(letterSpacing: -0.22),
                    ),
                  ),
                  Text(label, style: sheetText(12, color: p.muted)),
                ]),
              ),
            ),
          ),
        );
    final line = VerticalDivider(width: 1, thickness: 1, color: p.hairline);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(14)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: cell(BoardIcons.key, answerKey, 'Answer key', 'Answer key: $answerKey', onTap: onKey, opens: true, color: keyMissing ? p.red : null)),
          line,
          Expanded(child: cell(BoardIcons.scan, scanned.split('/').first, scannedLabel, scannedSay, small: scanned.contains('/') ? '/${scanned.split('/').last}' : null)),
          line,
          Expanded(
              child: cell(BoardIcons.flag, '$toCheck', 'To check', '${plural(toCheck, 'sheet')} to check', onTap: onCheck, opens: onCheck != null)),
          ]),
        ),
      ),
    );
  }
}
