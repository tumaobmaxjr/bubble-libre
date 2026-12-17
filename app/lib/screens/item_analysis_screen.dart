import 'dart:math' show max;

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
import '../widgets/set_tabs.dart';
import 'key_screen.dart';
import '../widgets/board_icons.dart';

/// Which questions a class found hardest, and what to reteach first.
class ItemAnalysisScreen extends ConsumerStatefulWidget {
  const ItemAnalysisScreen({super.key, required this.quizId, required this.classListId, this.set});

  final int quizId;
  final int classListId;

  /// The set shown first, on a quiz with more than one; else the first with something scored.
  final String? set;

  @override
  ConsumerState<ItemAnalysisScreen> createState() => _ItemAnalysisScreenState();
}

class _ItemAnalysisScreenState extends ConsumerState<ItemAnalysisScreen> {
  late String? _set = widget.set;

  Future<void> _save(Quiz quiz, String? set, String? keyJson, ClassList list, List<ItemStat> items) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}${set == null ? '' : ' Set $set'}, ${list.name}, item analysis'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      final status = await ref.read(shareCsvProvider)(itemAnalysisCsv(items, keyJson), '$name.csv');
      final said = csvSharedMessage(status);
      if (said != null) messenger.showSnackBar(SnackBar(content: Text(said)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save the CSV. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!, keys = await keysOf(db, quiz);
        final sheets = await sheetViews(db, quiz, classListId: widget.classListId);
        return (keys, await db.getClassList(widget.classListId), itemAnalysisBySet(keys, sheets, templateOf(quiz)));
      },
      builder: (context, (QuizKeys, ClassList, List<({String? set, List<ItemStat> items})>) data) {
        final (keys, list, sets) = data;
        final quiz = keys.quiz;
        final shown = sets.where((s) => s.set == _set).firstOrNull ?? sets.where((s) => s.items.isNotEmpty).firstOrNull ?? sets.first;
        final items = shown.items, keyJson = keys.jsonOf(shown.set);
        final p = context.palette;
        return Scaffold(
          appBar: AppBar(actions: [
            IconButton(
              tooltip: 'Answer key',
              icon: BoardIcons.key(),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: widget.quizId, set: shown.set ?? 'A'))),
            ),
            IconButton(
              tooltip: 'Export item analysis',
              icon: BoardIcons.export(),
              onPressed: items.isEmpty ? null : () => _save(quiz, shown.set, keyJson, list, items),
            ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Eyebrow(quiz.name, padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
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
                    if (shown.set case final set?)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 14),
                        child: SetTabs(letters: keys.letters, selected: set, onChanged: (l) => setState(() => _set = l)),
                      ),
                    if (items.isEmpty)
                      const EmptyNote('Scan sheets to see which questions were hard')
                    else
                      ..._findings(context, keyJson, items),
                  ]),
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 20),
                // The canvas dropped this line; it is the warning that goes with Export, so it stays, short as Results'.
                child: Row(spacing: 8, children: [
                  BoardIcons.shield(size: 16, color: p.muted),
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

  List<Widget> _findings(BuildContext context, String? keyJson, List<ItemStat> items) {
    final p = context.palette;
    final hardest = hardestFirst(items);
    // More than 75% is the copy for those left out, so exactly 75% stays listed. At least the 5 hardest show.
    final below = hardest.where((i) => i.percent <= _target).length;
    final listed = below == 0 ? <ItemStat>[] : hardest.take(max(5, below)).toList();
    final others = items.length - listed.length;
    final were = others == 1 ? 'was' : 'were';
    final head = sheetText(13, weight: FontWeight.w700, color: p.muted);
    return [
      if (hardest.first.right < hardest.first.counted) _Reteach(finding(hardest.first, keyJson)),
      if (listed.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 22, gutter, 6),
          child: Wrap(alignment: WrapAlignment.spaceBetween, children: [
            Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
              Text('Hardest first', style: head),
              Container(width: 2, height: 12, color: p.muted),
              Text('75% target', style: head),
            ]),
            Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
              Text('most chosen wrong', style: head),
              Text('right', style: head),
            ]),
          ]),
        ),
        RuledList(rows: [for (final i in listed) _row(context, i, keyJson)]),
      ],
      if (others > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 14),
          child: Semantics(
            label: '${listed.isEmpty ? 'All' : 'The other'} ${plural(others, 'question')} $were answered correctly by more than 75% of the class.',
            excludeSemantics: true,
            child: Row(spacing: 6, children: [
              BoardIcons.circleCheck(size: 15, color: p.ink),
              Text(listed.isEmpty ? 'All $others above 75%' : '$others more above 75%', style: sheetText(13, color: p.muted)),
            ]),
          ),
        ),
    ];
  }

  Widget _row(BuildContext context, ItemStat i, String? keyJson) {
    final p = context.palette;
    final f = finding(i, keyJson);
    final color = i.percent < _target ? p.red : p.ink; // 75% is a teaching target, not the quiz's pass mark
    final wrong = f.spread ? null : f.mostChosenWrong == blank ? 'blank' : 'chose ${f.mostChosenWrong}';
    final detail = f.spread
        ? 'wrong answers spread evenly'
        : f.mostChosenWrong == blank
            ? 'most left it blank'
            : 'most chose ${f.mostChosenWrong}';
    final big = largeText(context);
    // 40 and 52 are minimums: at larger text a question number or score grows instead of breaking
    final question = ConstrainedBox(constraints: const BoxConstraints(minWidth: 40), child: Text(f.question, softWrap: false, style: sheetText(17, weight: FontWeight.w800, color: p.ink)));
    // 26, or as tall as the letter at larger text
    final side = max(26.0, MediaQuery.textScalerOf(context).scale(13) * 1.3 + 8);
    // round for one letter; it grows for "A, B, C" or "A or C"
    final circle = Container(
      constraints: BoxConstraints(minWidth: side, minHeight: side),
      padding: EdgeInsets.symmetric(horizontal: f.answer.length > 1 ? 8 : 0),
      decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(side / 2)),
      child: Center(widthFactor: 1, heightFactor: 1, child: Text(f.answer, softWrap: false, style: sheetText(13, weight: FontWeight.w800, color: p.paper))),
    );
    final said = wrong == null ? null : Text(wrong, style: sheetText(12, color: p.muted));
    final score = ConstrainedBox(constraints: const BoxConstraints(minWidth: 52), child: Text('${f.right}/${f.total}', softWrap: false, textAlign: TextAlign.end, style: sheetText(16, weight: FontWeight.w800, color: color)));
    // The "right / total" text is the bar's alternative.
    final bar = ExcludeSemantics(child: _TargetBar(percent: i.percent, color: color));
    return RuledRow(
      gap: 12,
      title: Semantics(
        label: '${f.question}, answer ${f.answer}, $detail, ${f.right} of ${f.total} right',
        excludeSemantics: true,
        // At large text the bar goes under the words, as it can't squeeze between them.
        child: big
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
                Row(spacing: 12, children: [question, circle, Expanded(child: said ?? const SizedBox.shrink()), score]),
                bar,
              ])
            : Row(spacing: 12, children: [question, circle, Expanded(child: bar), ?said, score]),
      ),
    );
  }
}

/// A teaching target: the share of the class that should get a question right.
const _target = 75;

/// The question's bar: 8 high, with a tick at the 75% target.
class _TargetBar extends StatelessWidget {
  const _TargetBar({required this.percent, required this.color});
  final double percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 8,
      child: LayoutBuilder(
        builder: (context, box) => Stack(clipBehavior: Clip.none, children: [
          Container(decoration: BoxDecoration(color: p.hairline, borderRadius: BorderRadius.circular(4))),
          FractionallySizedBox(
            widthFactor: (percent / 100).clamp(0.0, 1.0),
            child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
          ),
          Positioned(
            left: box.maxWidth * _target / 100,
            top: -4,
            child: Container(width: 2, height: 16, decoration: BoxDecoration(color: p.muted, boxShadow: [BoxShadow(color: p.paper, spreadRadius: 1)])),
          ),
        ]),
      ),
    );
  }
}

/// The dark card: the hardest question and why it probably went wrong. In dark mode it is `soft`, so the yellow label reads.
class _Reteach extends StatelessWidget {
  const _Reteach(this.f);

  final ItemFinding f;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? p.soft : p.ink, fg = dark ? p.ink : p.paper;
    final body = sheetText(15, color: fg).copyWith(height: 1.45);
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
        margin: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(spacing: 6, children: [
            BoardIcons.flag(size: 14, color: p.needsYou),
            Text('RETEACH FIRST',
                semanticsLabel: 'Reteach this first',
                style: sheetText(12, weight: FontWeight.w700, color: p.needsYou).copyWith(letterSpacing: 0.72)),
          ]),
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, runSpacing: 8, children: [
            Text(f.question, style: sheetText(48, weight: FontWeight.w800, color: fg).copyWith(height: 1)),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${f.right}/${f.total}', style: sheetText(28, weight: FontWeight.w800, color: fg).copyWith(height: 1)),
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('got it right', style: sheetText(12, color: _faint))),
            ]),
          ]),
          const SizedBox(height: 14),
          if (f.spread)
            Text('Wrong answers are spread out.', style: body)
          else
            Wrap(spacing: 8, runSpacing: 6, children: [
              _chip(context, BoardIcons.check, 'Answer ${f.answer}', filled: false),
              _chip(context, BoardIcons.people, isBlank ? '$who left it blank' : '${f.mostChosenCount} chose ${f.mostChosenWrong}', filled: true),
            ]),
        ]),
      ),
    );
  }

  // #C9CCD0 on the card, in both themes
  static const _faint = Color(0xFFC9CCD0);

  Widget _chip(BuildContext context, BoardIcon icon, String text, {required bool filled}) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = filled ? p.onNeedsYou : (dark ? p.ink : p.paper);
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        // fixed white at 14%, whatever the theme
        color: filled ? p.needsYou : const Color(0xFFFBFBF8).withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        icon(size: 16, color: fg),
        Flexible(child: Text(text, style: sheetText(14, weight: filled ? FontWeight.w800 : FontWeight.w700, color: fg))),
      ]),
    );
  }
}
