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
import 'check_screen.dart';
import 'item_analysis_screen.dart';
import 'key_screen.dart';
import 'results_screen.dart';
import 'scan_screen.dart';
import 'sections_editor_screen.dart';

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

  Widget _tile(IconData icon, String title, String sub, VoidCallback onTap, {bool yellow = false}) {
    final p = context.palette;
    final fg = yellow ? p.onNeedsYou : p.ink;
    return SizedBox(
      width: (MediaQuery.sizeOf(context).width - 36 - 8) / 2,
      child: Material(
        color: yellow ? p.needsYou : p.soft,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: fg),
              const SizedBox(height: 6),
              Text(title, style: sheetText(15, weight: FontWeight.w800, color: fg)),
              Text(sub, style: sheetText(14, color: fg)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _stats(ClassStats st) {
    final p = context.palette;
    if (st.counted == 0) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
        child: Text('No finished sheets yet', style: sheetText(15, color: p.muted)),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${st.mps!.round()}%', style: sheetText(44, weight: FontWeight.w800)),
        Text('Mean percentage score (MPS)', style: sheetText(14, color: p.muted)),
        const SizedBox(height: 12),
        ScoreBands(bands: st.bands),
        const SizedBox(height: 12),
        Wrap(spacing: 18, runSpacing: 4, children: [
          for (final t in ['${st.passed} passed', '${fmtNum(st.highest!)} highest', '${fmtNum(st.lowest!)} lowest'])
            Text(t, style: sheetText(15, weight: FontWeight.w700)),
        ]),
      ]),
    );
  }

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
        final st = classStats(mine);
        final toCheck = mine.fold(0, (n, s) => n + s.toCheck);
        final created = quiz.createdAt;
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  _tile(Icons.print_outlined, 'Print', printed ? 'Printed' : 'Not yet', () => _print(quiz)),
                  _tile(Icons.key_outlined, 'Answer key', hasKey ? 'Set' : 'Not set yet',
                      () => _open(KeyScreen(quizId: quiz.id))),
                  if (toCheck > 0)
                    _tile(Icons.fact_check_outlined, 'Check', '$toCheck to check',
                        () => _open(CheckScreen(quizId: quiz.id, classListId: selected!)),
                        yellow: true),
                ]),
              ),
              if (!printed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  child: Text('Print one copy, then photocopy the rest.', style: sheetText(15, color: p.muted)),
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
              _stats(st),
              if (st.waiting > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  child: Text('${st.waiting} waiting for a check', style: sheetText(14, color: p.muted)),
                ),
              const SizedBox(height: 16),
              RuledList(rows: [
                RuledRow(
                  title: const Text('Item analysis'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: selected == null ? null : () => _open(ItemAnalysisScreen(quizId: quiz.id, classListId: selected)),
                ),
                for (final classId in classIds)
                  RuledRow(
                    title: const Text('Students'),
                    subtitle: Text(
                        '${lists[classId]!.name}, ${plural(sheets.where((s) => s.row.classListId == classId).length, 'student')}'),
                    trailing: _toCheck(sheets, classId) > 0
                        ? Highlight(child: Text('${_toCheck(sheets, classId)} to check'))
                        : null,
                    onTap: () => _open(ResultsScreen(quizId: quiz.id, classListId: classId)),
                  ),
              ]),
            ],
          ),
          bottom: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.icon(
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Scan'),
              onPressed: hasKey ? () => _open(ScanScreen(quizId: quiz.id)) : null,
            ),
            if (!hasKey)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Set the answer key first', textAlign: TextAlign.center, style: sheetText(15, color: p.muted)),
              ),
          ]),
        );
      },
    );
  }
}
