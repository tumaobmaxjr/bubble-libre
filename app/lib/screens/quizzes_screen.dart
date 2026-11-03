import 'package:flutter/material.dart';

import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'class_lists_screen.dart';
import 'new_quiz_screen.dart';
import 'quiz_screen.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Home: every quiz on the phone by date, Coming up then Done.
class QuizzesScreen extends StatelessWidget {
  const QuizzesScreen({super.key, @visibleForTesting this.today});

  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    return Live(
      load: quizSummaries,
      builder: (context, List<QuizSummary> quizzes) {
        final now = today ?? DateTime.now();
        final sections = homeSections(quizzes, now);
        final t = DateTime(now.year, now.month, now.day);
        return TitledPage(
          title: 'Quizzes',
          actions: [
            IconButton(
              tooltip: 'Class lists',
              icon: const Icon(Icons.groups_outlined),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ClassListsScreen())),
            ),
          ],
          body: quizzes.isEmpty
              ? const EmptyNote('No quizzes yet. Make one to print.')
              : SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (sections.comingUp.isNotEmpty) ..._section(context, 'Coming up', sections.comingUp, t, done: false),
                    if (sections.done.isNotEmpty) ..._section(context, 'Done', sections.done, t, done: true),
                  ]),
                ),
          bottom: FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewQuizScreen())),
            icon: const Icon(Icons.add),
            label: const Text('New quiz'),
          ),
        );
      },
    );
  }

  List<Widget> _section(BuildContext context, String heading, List<QuizSummary> rows, DateTime t, {required bool done}) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Text(heading, style: sheetText(14, weight: FontWeight.w700, color: context.palette.muted)),
        ),
        RuledList(rows: [for (final q in rows) _row(context, q, t, done)]),
      ];

  Widget _row(BuildContext context, QuizSummary q, DateTime t, bool done) {
    final p = context.palette;
    final s = classStats(q.sheets);
    final mps = s.mps;
    final Widget? trailing = q.toCheck > 0
        ? Semantics(
            label: '${q.toCheck} to check',
            excludeSemantics: true,
            child: Highlight(child: Text('${q.toCheck}', style: sheetText(18, weight: FontWeight.w800))),
          )
        : done && mps != null
            ? Row(spacing: 8, mainAxisSize: MainAxisSize.min, children: [
                ScoreBands(bands: s.bands, compact: true),
                Text('${mps.round()}', style: sheetText(22, weight: FontWeight.w800, color: p.ink)),
              ])
            : null;
    final icon = q.quiz.printedAt == null
        ? Icons.print_outlined
        : q.quiz.keyJson == null
            ? Icons.key_outlined
            : Icons.fact_check_outlined;
    return RuledRow(
      leading: _dateTile(context, q.day, t, done),
      title: Text(q.quiz.name, style: sheetText(16, weight: FontWeight.w700, color: p.ink)),
      subtitle: Row(spacing: 4, children: [
        Icon(icon, size: 14, color: p.muted),
        Expanded(child: Text(todo(q))),
      ]),
      trailing: trailing,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuizScreen(quizId: q.quiz.id))),
    );
  }

  Widget _dateTile(BuildContext context, DateTime? d, DateTime t, bool done) {
    final p = context.palette;
    final isToday = d == t;
    final top = d == null ? '' : isToday ? 'Today' : done ? _months[d.month - 1] : _weekdays[d.weekday - 1];
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48),
      child: d == null
          ? const SizedBox.shrink()
          : Column(mainAxisSize: MainAxisSize.min, children: [
              Text(top, style: sheetText(12, weight: FontWeight.w700, color: p.muted)),
              Text('${d.day}', style: sheetText(24, weight: FontWeight.w800, color: p.ink)),
            ]),
    );
  }
}
