import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'key_screen.dart';
import '../widgets/board_icons.dart';

/// Which questions a class found hardest, and what to reteach first.
class ItemAnalysisScreen extends ConsumerWidget {
  const ItemAnalysisScreen({super.key, required this.quizId, required this.classListId});

  final int quizId;
  final int classListId;

  Future<void> _save(BuildContext context, WidgetRef ref, Quiz quiz, ClassList list, List<ItemStat> items) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}, ${list.name}, item analysis'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      await ref.read(shareCsvProvider)(itemAnalysisCsv(items, quiz.keyJson), '$name.csv');
      messenger.showSnackBar(const SnackBar(content: Text('Saved as CSV')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save the CSV. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(quizId))!;
        final sheets = await sheetViews(db, quiz, classListId: classListId);
        return (quiz, await db.getClassList(classListId), itemAnalysis(sheets, templateOf(quiz)), sheets.length);
      },
      builder: (context, (Quiz, ClassList, List<ItemStat>, int) data) {
        final (quiz, list, items, _) = data;
        final p = context.palette;
        return Scaffold(
          appBar: AppBar(actions: [
            IconButton(
              tooltip: 'Answer key',
              icon: BoardIcons.key(),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: quizId))),
            ),
            IconButton(
              tooltip: 'Export item analysis',
              icon: BoardIcons.export(),
              onPressed: items.isEmpty ? null : () => _save(context, ref, quiz, list, items),
            ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
                      child: Text(quiz.name, style: sheetText(15, color: p.muted)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 2, gutter, 0),
                      child: Text('Hard questions',
                          style: pageTitle(p.ink)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      // The canvas names only the quiz; the class stays, as this is one class's analysis.
                      child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                        ClassDot(list),
                        Flexible(child: Text(list.name, style: sheetText(15, weight: FontWeight.w600, color: p.muted))),
                      ]),
                    ),
                    if (items.isEmpty)
                      const EmptyNote('Scan sheets to see which questions were hard')
                    else
                      ..._findings(context, quiz, items),
                  ]),
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 20),
                // The canvas dropped this line; it is the warning that goes with Export, so it stays, short as Results'.
                child: Row(spacing: 8, children: [
                  Icon(Icons.shield_outlined, size: 18, color: p.muted),
                  Expanded(
                    child: Text('Exports show names and IDs. Staff only.',
                        semanticsLabel: 'Exports include full student names and IDs. Share them only with school staff.',
                        style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  List<Widget> _findings(BuildContext context, Quiz quiz, List<ItemStat> items) {
    final p = context.palette;
    final hardest = hardestFirst(items);
    // More than 75% is the copy for those left out, so exactly 75% stays listed.
    final listed = [for (final i in hardest) if (i.percent <= 75) i];
    final others = items.length - listed.length;
    final were = others == 1 ? 'was' : 'were';
    return [
      if (hardest.first.right < hardest.first.counted) _Reteach(finding(hardest.first, quiz.keyJson)),
      if (listed.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 22, gutter, 6),
          child: Wrap(alignment: WrapAlignment.spaceBetween, children: [
            Text('Hardest first', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
            Row(mainAxisSize: MainAxisSize.min, spacing: 18, children: [
              Row(spacing: 4, children: [
                Icon(Icons.people_outline, size: 14, color: p.muted),
                Text('top wrong', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
              ]),
              Text('right', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
            ]),
          ]),
        ),
        RuledList(rows: [for (final i in listed) _row(context, i, quiz)]),
      ],
      if (others > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 14),
          child: Semantics(
            label: '${listed.isEmpty ? 'All' : 'The other'} ${plural(others, 'question')} $were answered correctly by more than 75% of the class.',
            excludeSemantics: true,
            child: Row(spacing: 6, children: [
              Icon(Icons.check, size: 16, color: p.muted),
              Text(listed.isEmpty ? 'All $others above 75%' : '$others more above 75%', style: sheetText(13, color: p.muted)),
            ]),
          ),
        ),
    ];
  }

  Widget _row(BuildContext context, ItemStat i, Quiz quiz) {
    final p = context.palette;
    final f = finding(i, quiz.keyJson);
    final color = i.percent < quiz.passPercent ? p.red : p.ink;
    final wrong = f.spread ? null : f.mostChosenWrong == blank ? 'blank' : f.mostChosenWrong;
    final detail = f.spread
        ? 'wrong answers spread evenly'
        : f.mostChosenWrong == blank
            ? 'most left it blank'
            : 'most chose ${f.mostChosenWrong}';
    return RuledRow(
      title: Semantics(
        label: '${f.question}, answer ${f.answer}, $detail, ${f.right} of ${f.total} right',
        excludeSemantics: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, spacing: 10, children: [
          // A Wrap, so the question, its answer and the top wrong answer reflow at large text.
          Expanded(
            child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 30),
                child: Text(f.question, style: sheetText(17, weight: FontWeight.w800, color: p.ink)),
              ),
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle),
                child: Text(f.answer, style: sheetText(13, weight: FontWeight.w800, color: p.paper)),
              ),
              if (wrong != null)
                Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                  Icon(Icons.people_outline, size: 14, color: p.muted),
                  Text(wrong, style: sheetText(13, weight: FontWeight.w700, color: p.muted)),
                ]),
            ]),
          ),
          Text('${f.right}/${f.total}', style: sheetText(17, weight: FontWeight.w800, color: color)),
        ]),
      ),
      // The "right / total" text is the bar's alternative.
      subtitle: Padding(
        padding: const EdgeInsets.fromLTRB(50, 8, 0, 0),
        child: ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: i.percent / 100, minHeight: 8, backgroundColor: p.hairline, color: color),
          ),
        ),
      ),
    );
  }
}

/// The dark card: the hardest question and why it probably went wrong.
class _Reteach extends StatelessWidget {
  const _Reteach(this.f);

  final ItemFinding f;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final body = sheetText(15, color: p.paper).copyWith(height: 1.45);
    final who = plural(f.mostChosenCount, 'student');
    final isBlank = f.mostChosenWrong == blank;
    // The chips say it short; a screen reader still gets the whole sentence.
    final said = f.spread
        ? 'Reteach this first. ${f.question}, ${f.right} of ${f.total} got it right. Wrong answers are spread out.'
        : 'Reteach this first. ${f.question}, ${f.right} of ${f.total} got it right. The answer is ${f.answer}, but '
            '${isBlank ? '$who left it blank' : '$who chose ${f.mostChosenWrong}'}'
            '${!isBlank && f.mostChosenCount > 1 ? '. Likely a shared misunderstanding.' : '.'}';
    return Semantics(
      label: said,
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(gutter, 20, gutter, 0),
        padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 16),
        decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('RETEACH FIRST',
              semanticsLabel: 'Reteach this first',
              style: sheetText(12, weight: FontWeight.w700, color: p.outline).copyWith(letterSpacing: 0.72)),
          const SizedBox(height: 6),
          Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
            Text(f.question, style: sheetText(40, weight: FontWeight.w800, color: p.paper).copyWith(height: 1)),
            Text('${f.right}/${f.total} got it right', style: sheetText(17, weight: FontWeight.w700, color: p.paper)),
          ]),
          const SizedBox(height: 10),
          if (f.spread)
            Text('Wrong answers are spread out.', style: body)
          else
            Wrap(spacing: 8, runSpacing: 6, children: [
              _chip(context, Icons.check, 'Answer ${f.answer}', filled: false),
              _chip(context, Icons.people_outline, isBlank ? '$who left it blank' : '${f.mostChosenCount} chose ${f.mostChosenWrong}', filled: true),
            ]),
        ]),
      ),
    );
  }

  Widget _chip(BuildContext context, IconData icon, String text, {required bool filled}) {
    final p = context.palette;
    final fg = filled ? p.onNeedsYou : p.paper;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? p.needsYou : null,
        border: filled ? null : Border.all(color: p.outline),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        Icon(icon, size: 16, color: fg),
        Text(text, style: sheetText(14, weight: FontWeight.w700, color: fg)),
      ]),
    );
  }
}
