import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/page.dart' show largeText;
import 'load.dart';
import 'parts.dart';

/// The class's latest quiz at a glance: its bar, and how many passed on each of the newest quizzes.
class ClassSummaryCard extends StatelessWidget {
  const ClassSummaryCard(this.data, this.latest, {super.key, required this.onOpen});

  final DashboardData data;
  final QuizEntry latest;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = latest.summary;
    Widget name(Palette p) => Text(latest.quiz.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: sheetText(15, weight: FontWeight.w800, color: p.ink));
    final strip = data.quizzes.length > 3 ? data.quizzes.sublist(data.quizzes.length - 3) : data.quizzes;
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: onOpen,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // name, progress, then the sheets to check at the right edge; at big text they wrap
            if (largeText(context))
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [name(p), QuizPills(latest)])
            else
              Row(spacing: 8, children: [
                Flexible(child: name(p)),
                if (s.done(newerQuizExists: latest.newerExists)) const DonePill() else ProgressPill(s.scanned, s.total, typed: s.withResult - s.scanned),
                const Spacer(),
                if (s.toCheck > 0) toCheckPill(s.toCheck),
              ]),
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 7),
              child: StackedBar(s, newerQuizExists: latest.newerExists, height: 12, label: barLabel(latest.quiz.name, s, newerQuizExists: latest.newerExists)),
            ),
            BarLegend(s, newerQuizExists: latest.newerExists),
          ]),
        ),
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
          child: Row(spacing: 14, children: [
            Text('Passed,\nby quiz', style: sheetText(12, weight: FontWeight.w700, color: p.muted).copyWith(height: 1.2)),
            Expanded(
              child: Semantics(
                label: 'Students passed per quiz: ${[for (final e in strip) '${e.quiz.name}, ${e.summary.passed} of ${e.summary.passedOutOf(newerQuizExists: e.newerExists)}'].join('; ')}',
                excludeSemantics: true,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final e in strip) Flexible(child: _Mini(e)),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// One quiz in "Passed, by quiz": a tiny bar filled to the share that passed, its number, and passed/scored.
class _Mini extends StatelessWidget {
  const _Mini(this.e);

  final QuizEntry e;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = e.summary;
    final of = s.passedOutOf(newerQuizExists: e.newerExists);
    final share = of == 0 ? 0.0 : s.passed / of;
    return Tooltip(
      // Long press names the quiz: the strip has room for its number only.
      message: 'Q${e.number}: ${e.quiz.name}',
      excludeFromSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, spacing: 5, children: [
        Container(
          width: 8,
          height: 22,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(color: p.hairline, borderRadius: BorderRadius.circular(2)),
          child: Container(height: 22 * share, decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(2))),
        ),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Q${e.number}', style: sheetText(12, color: p.muted).copyWith(height: 1.1)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(of == 0 ? '–' : '${s.passed}/$of', style: sheetText(13, weight: FontWeight.w800, color: p.ink).copyWith(height: 1.1)),
            ),
          ]),
        ),
      ]),
    );
  }
}
