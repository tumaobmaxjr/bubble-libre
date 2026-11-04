import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/db.dart';
import '../data/stats.dart';
import '../data/quiz_data.dart';
import '../sheet/pdf.dart';
import '../theme.dart';
import '../widgets/highlight.dart';
import '../widgets/charts.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/sheet_preview.dart';
import 'check_screen.dart';
import 'item_analysis_screen.dart';
import 'key_screen.dart';
import 'results_screen.dart';
import 'scan_screen.dart';
import 'sections_editor_screen.dart';

enum _Step { check, print, key, scan }

/// One quiz: its date, what is left to do, and how the class did.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, required this.quizId});

  final int quizId;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  int? _classId; // null: the class of the latest sheet

  Future<void> _print(Quiz quiz) async {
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

  Future<void> _pickDate(Quiz quiz) async {
    final db = ref.read(dbProvider);
    final d = await showDatePicker(
        context: context,
        initialDate: quiz.quizDate ?? DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (d != null) await db.setQuizDate(quiz.id, DateTime(d.year, d.month, d.day));
  }

  void _open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  static int _toCheck(List<SheetView> sheets, int classId) =>
      sheets.where((s) => s.row.classListId == classId).fold(0, (n, s) => n + s.toCheck);

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = await db.getQuiz(widget.quizId);
        if (quiz == null) return null;
        final lists = {for (final c in await db.allClassLists()) c.id: c};
        return (quiz, await sheetViews(db, quiz), lists);
      },
      builder: (context, (Quiz, List<SheetView>, Map<int, ClassList>)? data) {
        if (data == null) return const Scaffold();
        final (quiz, sheets, lists) = data;
        final p = context.palette;
        final t = templateOf(quiz);
        final printed = quiz.printedAt != null;
        final locked = AppDb.isLocked(quiz, scanned: sheets.isNotEmpty);
        final spec = specOf(quiz);
        final paper = t.widthMm < 212 ? 'A4' : 'Letter';
        final hasKey = quiz.keyJson != null;
        final classIds = {for (final s in sheets) s.row.classListId}.toList();
        final latest = latestSheet(sheets)?.classListId;
        final selected = classIds.contains(_classId) ? _classId : latest;
        final mine = [for (final s in sheets) if (s.row.classListId == selected) s];
        final st = classStats(mine, quiz.passPercent);
        final toCheck = mine.fold(0, (n, s) => n + s.toCheck);
        final created = quiz.createdAt;
        void print() => _print(quiz);
        void key() => _open(KeyScreen(quizId: quiz.id));
        void scan() => _open(ScanScreen(quizId: quiz.id, classListId: selected));
        final className = selected == null ? null : lists[selected]!.name;
        // Sheets can be scanned from copies of an unprinted quiz: then Print is not the next step.
        final step = toCheck > 0
            ? _Step.check
            : !printed && sheets.isEmpty
                ? _Step.print
                : !hasKey
                    ? _Step.key
                    : _Step.scan;
        final (nextIcon, nextLabel, nextTap, status) = switch (step) {
          _Step.check => (
              Icons.fact_check_outlined,
              'Check',
              () => _open(CheckScreen(quizId: quiz.id, classListId: selected!)),
              '${plural(toCheck, 'item')} to check on ${plural(mine.where((s) => s.toCheck > 0).length, 'sheet')}',
            ),
          _Step.print => (Icons.print_outlined, 'Print', print, 'Not printed yet'),
          _Step.key => (Icons.key_outlined, 'Answer key', key, 'Answer key not set'),
          _Step.scan => (
              Icons.document_scanner_outlined,
              className == null ? 'Scan' : 'Scan $className',
              scan,
              mine.isEmpty ? 'Ready to scan' : '${plural(mine.length, 'sheet')} scanned, none to check',
            ),
        };
        return TitledPage(
          title: quiz.name,
          subtitle: '${plural(questionCount(t), 'question')}, $paper',
          actions: [
            if (spec != null)
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                // A locked quiz is copied to edit: printed sheets must never be read against a changed layout.
                tooltip: locked ? 'Edit a copy' : 'Edit',
                onPressed: () => _open(SectionsEditorScreen(
                    paper: spec['paper'] as String? ?? 'a4',
                    spec: spec,
                    quizId: locked ? null : quiz.id,
                    copyOf: locked ? quiz.id : null,
                    quizDate: quiz.quizDate)),
              ),
          ],
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, children: [
                  InkWell(
                    onTap: () => _pickDate(quiz),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                        Icon(Icons.calendar_today_outlined, size: 20, color: p.ink),
                        Text(quiz.quizDate == null ? 'No date' : dayLabel(quiz.quizDate!),
                            style: sheetText(15, weight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                  if (created != null) Text('Made ${months[created.month - 1]} ${created.day}', style: sheetText(14, color: p.muted)),
                ]),
              ),
              if (classIds.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                  child: Wrap(spacing: 8, children: [
                    for (final id in classIds)
                      ChoiceChip(
                        label: Text(lists[id]!.name),
                        selected: id == selected,
                        onSelected: (_) => setState(() => _classId = id),
                      ),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  Text(status, style: sheetText(20, weight: FontWeight.w800)),
                  if (step == _Step.print) Text('Print one copy, then photocopy the rest.', style: sheetText(15, color: p.muted)),
                ]),
              ),
              if (st.counted > 0) ClassSummary(st, passPercent: quiz.passPercent),
              RuledList(rows: [
                if (step != _Step.print)
                  RuledRow(icon: Icons.print_outlined, title: const Text('Print'), subtitle: Text(printed ? 'Printed' : 'Not yet'), onTap: print),
                if (step != _Step.key)
                  RuledRow(icon: Icons.key_outlined, title: const Text('Answer key'), subtitle: Text(hasKey ? 'Set' : 'Not set yet'), onTap: key),
                if (step != _Step.scan)
                  RuledRow(
                    icon: Icons.document_scanner_outlined,
                    title: Text('Scan', style: hasKey ? null : TextStyle(color: p.muted)),
                    subtitle: !hasKey ? const Text('Set the answer key first') : className == null ? null : Text(className),
                    onTap: hasKey ? scan : null,
                  ),
                // Scan starts in the selected class; a class with no sheets yet has no chip to select.
                if (hasKey && selected != null && lists.length > 1)
                  RuledRow(
                    icon: Icons.document_scanner_outlined,
                    title: const Text('Scan another class'),
                    onTap: () => _open(ScanScreen(quizId: quiz.id)),
                  ),
                if (selected != null)
                  RuledRow(
                    icon: Icons.analytics_outlined,
                    title: const Text('Item analysis'),
                    onTap: () => _open(ItemAnalysisScreen(quizId: quiz.id, classListId: selected)),
                  ),
                for (final classId in classIds)
                  RuledRow(
                    icon: Icons.groups_outlined,
                    title: const Text('Students'),
                    subtitle: Text(
                        '${lists[classId]!.name}, ${plural(sheets.where((s) => s.row.classListId == classId).length, 'sheet')}'),
                    // The selected class's count is in the status line above.
                    trailing: classId != selected && _toCheck(sheets, classId) > 0
                        ? Highlight(child: Text('${_toCheck(sheets, classId)} to check'))
                        : null,
                    onTap: () => _open(ResultsScreen(quizId: quiz.id, classListId: classId)),
                  ),
              ]),
              if (st.counted == 0)
                Padding(padding: const EdgeInsets.all(18), child: SheetPreview(t)),
            ],
          ),
          bottom: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
              textStyle: sheetText(19, weight: FontWeight.w800),
              iconSize: 24,
              backgroundColor: toCheck > 0 ? p.needsYou : null,
              foregroundColor: toCheck > 0 ? p.onNeedsYou : null,
            ),
            icon: Icon(nextIcon),
            label: Text(nextLabel),
            onPressed: nextTap,
          ),
        );
      },
    );
  }
}
