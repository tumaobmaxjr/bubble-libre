import 'package:flutter/material.dart';

import '../../data/dates.dart';
import '../../data/db.dart';
import '../../data/quiz_data.dart' show plural, quizDay;
import '../../theme.dart';
import '../../widgets/board_icons.dart';
import '../../widgets/page.dart' show EmptyNote, largeText;
import 'load.dart';
import 'parts.dart';

/// "Nov 4 · ", or nothing for a quiz with no date.
String _dayPrefix(Quiz quiz) {
  final d = quizDay(quiz);
  return d == null ? '' : '${months[d.month - 1]} ${d.day} · ';
}

/// Newest first, each with its bar, how many passed and the class average.
List<Widget> quizzesTab(BuildContext context, DashboardData data, {required VoidCallback onNew, required void Function(QuizEntry) onOpen}) {
  final p = context.palette;
  final newestFirst = data.quizzes.reversed.toList();
  return [
    Container(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
      child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        Text('Newest first · all quizzes, scroll for older', style: sheetText(12, weight: FontWeight.w700, color: p.muted)),
        // 48 to tap
        InkWell(
          onTap: onNew,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
              BoardIcons.plus(size: 16, color: p.ink),
              Text('New quiz', style: sheetText(14, weight: FontWeight.w700, color: p.ink)),
            ]),
          ),
        ),
      ]),
    ),
    if (newestFirst.isEmpty) const EmptyNote('No quizzes yet'),
    for (final e in newestFirst) _QuizRow(e, onTap: () => onOpen(e)),
    if (newestFirst.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: BoardIcons.lock(size: 14, color: p.muted)),
          Expanded(child: Text('Class totals only. Open a quiz to see each student.', style: sheetText(12, color: p.muted))),
        ]),
      ),
  ];
}

class _QuizRow extends StatelessWidget {
  const _QuizRow(this.e, {required this.onTap});

  final QuizEntry e;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = e.summary;
    final avg = s.average(newerQuizExists: e.newerExists);
    final zeros = s.zeros(newerQuizExists: e.newerExists);
    final missed = zeros == 0 ? null : '$zeros absent ${zeros == 1 ? 'counts' : 'count'} as 0';
    final below = avg != null && avg < e.quiz.passPercent;
    final shown = avg == null ? null : (avg < e.quiz.passPercent ? avg.floor() : avg.round());
    return TabRow(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // at big text the pills go under the name, so the name and the count keep the width
        Row(spacing: 8, crossAxisAlignment: largeText(context) ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.quiz.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: sheetText(16, weight: FontWeight.w800, color: p.ink)),
                Text('${_dayPrefix(e.quiz)}${s.scannedText(newerQuizExists: e.newerExists)}', style: sheetText(12, color: p.muted)),
              ]),
              if (largeText(context)) QuizPills(e, progress: s.toCheck == 0),
            ]),
          ),
          if (!largeText(context)) QuizPills(e, progress: s.toCheck == 0),
          BoardIcons.chevronRight(size: 15, color: p.muted, stroke: 2.2),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: StackedBar(s, newerQuizExists: e.newerExists, height: 8, label: barLabel(e.quiz.name, s, newerQuizExists: e.newerExists)),
        ),
        Wrap(spacing: 14, runSpacing: 2, children: [
          if (s.counted == 0)
            Text('Nothing scored yet', style: sheetText(13, color: p.muted))
          else ...[
            Text.rich(TextSpan(children: [
              TextSpan(text: '${s.passed}', style: sheetText(13, weight: FontWeight.w700, color: p.ink)),
              TextSpan(text: ' of ${s.passedOutOf(newerQuizExists: e.newerExists)} passed'),
            ]), style: sheetText(13, color: p.ink)),
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Class average '),
              TextSpan(text: '$shown%', style: sheetText(13, weight: FontWeight.w700, color: below ? p.red : p.ink)),
              TextSpan(text: missed == null ? '' : ' · $missed'),
            ]), style: sheetText(13, color: p.muted), semanticsLabel: 'Class average $shown percent${below ? ', below the pass mark' : ''}${missed == null ? '' : ', $missed'}'),
          ],
        ]),
      ]),
    );
  }
}

/// Newest first, each with its most missed question.
List<Widget> hardTab(BuildContext context, DashboardData data, {required void Function(QuizEntry) onOpen}) {
  final p = context.palette;
  final newestFirst = data.quizzes.reversed.toList();
  return [
    Container(
      padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
      child: Text('Pick a quiz to see its item analysis', style: sheetText(12, weight: FontWeight.w700, color: p.muted)),
    ),
    if (newestFirst.isEmpty) const EmptyNote('No quizzes yet'),
    for (final e in newestFirst) _HardRow(e, data.hard[e.quiz.id]!, onTap: () => onOpen(e)),
    const SizedBox(height: 20),
  ];
}

class _HardRow extends StatelessWidget {
  const _HardRow(this.e, this.h, {required this.onTap});

  final QuizEntry e;
  final HardLine h;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = e.summary.done(newerQuizExists: e.newerExists);
    final top = h.top;
    return TabRow(
      onTap: onTap,
      padding: 14,
      child: Row(spacing: 12, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.quiz.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: sheetText(16, weight: FontWeight.w800, color: p.ink)),
            Text('${_dayPrefix(e.quiz)}${plural(h.sheets, 'sheet')}${done ? '' : ' so far'}', style: sheetText(12, color: p.muted)),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: top == null
                  ? Text('Nothing scored yet', style: sheetText(13, color: p.muted))
                  : Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Container(
                        constraints: const BoxConstraints(minWidth: 34, minHeight: 24),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(6)),
                        child: Center(widthFactor: 1, child: Text(top.question, style: sheetText(13, weight: FontWeight.w800, color: p.paper))),
                      ),
                      if (top.right == top.total)
                        Text('No question was missed', style: sheetText(13, color: p.ink))
                      else
                        Text.rich(TextSpan(children: [
                          TextSpan(text: 'Most missed · ${top.answer.isEmpty ? '' : 'answer ${top.answer} · '}'),
                          TextSpan(text: '${top.right}/${top.total}', style: sheetText(13, weight: FontWeight.w700, color: p.red)),
                          const TextSpan(text: ' right'),
                        ]), style: sheetText(13, color: p.ink)),
                    ]),
            ),
            if (top != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  h.below == 0
                      ? 'Every question is at the ${DashboardData.hardTarget}% target'
                      : '${plural(h.below, 'question')} below the ${DashboardData.hardTarget}% target',
                  style: sheetText(12, color: p.muted),
                ),
              ),
          ]),
        ),
        BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
      ]),
    );
  }
}
