import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'key_screen.dart';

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
        final (quiz, list, items, scanned) = data;
        final p = context.palette;
        return Scaffold(
          appBar: AppBar(actions: [
            OutlinedButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: quizId))),
              child: const Text('Answer key'),
            ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Eyebrow('Item analysis', padding: EdgeInsets.fromLTRB(18, 6, 18, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                      child: Text('Which questions were hard',
                          style: sheetText(30, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.3, height: 1.15)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                      child: Text('${quiz.name} · ${list.name} · ${plural(scanned, 'sheet')} scanned', style: sheetText(15, color: p.muted)),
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
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                  FilledButton(
                    onPressed: items.isEmpty ? null : () => _save(context, ref, quiz, list, items),
                    child: const Text('Export item analysis'),
                  ),
                  Text('Exports include full student names and IDs. Share them only with school staff.',
                      style: sheetText(13, color: p.muted).copyWith(height: 1.4)),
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
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Hardest first', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
            Text('Got it right', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
          ]),
        ),
        RuledList(rows: [for (final i in listed) _row(context, i, quiz)]),
      ],
      if (others > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Text(
            '${listed.isEmpty ? 'All' : 'The other'} ${plural(others, 'question')} $were answered correctly by more than 75% of the class.',
            style: sheetText(13, color: p.muted),
          ),
        ),
    ];
  }

  Widget _row(BuildContext context, ItemStat i, Quiz quiz) {
    final p = context.palette;
    final f = finding(i, quiz.keyJson);
    final color = i.percent < quiz.passPercent ? p.red : p.ink;
    final detail = f.spread
        ? 'wrong answers spread evenly'
        : f.mostChosenWrong == blank
            ? 'most left it blank'
            : 'most chose ${f.mostChosenWrong}';
    return RuledRow(
      title: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, spacing: 10, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 40),
          child: Text(f.question, style: sheetText(17, weight: FontWeight.w800, color: p.ink)),
        ),
        Expanded(child: Text('answer ${f.answer} · $detail', style: sheetText(13, color: p.muted))),
        Text('${f.right} / ${f.total}', style: sheetText(17, weight: FontWeight.w800, color: color)),
      ]),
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
    TextSpan bold(String s) => TextSpan(text: s, style: const TextStyle(fontWeight: FontWeight.w700));
    final who = plural(f.mostChosenCount, 'student');
    final isBlank = f.mostChosenWrong == blank;
    return MergeSemantics(
      child: Container(
        margin: const EdgeInsets.fromLTRB(18, 20, 18, 0),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('RETEACH THIS FIRST',
              semanticsLabel: 'Reteach this first',
              style: sheetText(12, weight: FontWeight.w700, color: p.outline).copyWith(letterSpacing: 0.72)),
          const SizedBox(height: 6),
          Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
            Text(f.question, style: sheetText(40, weight: FontWeight.w800, color: p.paper).copyWith(height: 1)),
            Text('${f.right} of ${f.total} got it right', style: sheetText(17, weight: FontWeight.w700, color: p.paper)),
          ]),
          const SizedBox(height: 8),
          if (f.spread)
            Text('Wrong answers are spread out.', style: body)
          else
            Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'The answer is '),
                  bold(f.answer),
                  const TextSpan(text: ', but '),
                  bold(isBlank ? '$who left it blank' : '$who chose ${f.mostChosenWrong}'),
                  // A blank is not a misunderstanding, and one student is not shared.
                  TextSpan(text: !isBlank && f.mostChosenCount > 1 ? '. Likely a shared misunderstanding.' : '.'),
                ]),
                style: body),
        ]),
      ),
    );
  }
}
