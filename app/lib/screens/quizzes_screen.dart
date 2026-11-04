import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'new_quiz_screen.dart';
import 'quiz_screen.dart';
import 'scan_screen.dart';

/// Home: the quiz being scanned on a card, then every other quiz by date, Coming up then Marked.
class QuizzesScreen extends StatelessWidget {
  const QuizzesScreen({super.key, @visibleForTesting this.today});

  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    return Live(
      load: quizSummaries,
      builder: (context, List<QuizSummary> quizzes) {
        final now = today ?? DateTime.now();
        final card = inProgress(quizzes);
        final sections = homeSections([for (final q in quizzes) if (q != card?.quiz) q], now);
        final t = DateTime(now.year, now.month, now.day);
        return TitledPage(
          title: 'Quizzes',
          actions: [
            IconButton(
              tooltip: 'New quiz',
              iconSize: 26,
              icon: const Icon(Icons.add),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewQuizScreen())),
            ),
          ],
          body: quizzes.isEmpty
              ? const EmptyNote('No quizzes yet. Make one to print.')
              : SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // Light in both themes: the card is yellow in both.
                    if (card != null) Theme(data: bubbleLibreTheme(), child: _InProgressCard(card.quiz, card.cls)),
                    if (sections.comingUp.isNotEmpty) ..._section(context, 'Coming up', sections.comingUp, t, marked: false),
                    if (sections.done.isNotEmpty) ..._section(context, 'Marked', sections.done, t, marked: true),
                  ]),
                ),
        );
      },
    );
  }

  List<Widget> _section(BuildContext context, String heading, List<QuizSummary> rows, DateTime t, {required bool marked}) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 6),
          child: Text(heading, style: sheetText(14, weight: FontWeight.w700, color: context.palette.muted)),
        ),
        RuledList(rows: [for (final q in rows) _row(context, q, t, marked)]),
      ];

  Widget _row(BuildContext context, QuizSummary q, DateTime t, bool marked) {
    final p = context.palette;
    final average = marked ? q.average : null;
    final below = average != null && average < q.quiz.passPercent;
    return RuledRow(
      leading: _dateTile(context, q.day, t, marked),
      title: Text(q.quiz.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
      subtitle: Text(homeLine(q, marked: marked)),
      trailing: average == null
          ? Icon(Icons.chevron_right, size: 18, color: p.muted)
          // Floored below the mark: 69.57 must not read "70%" in red at a 70 mark.
          : Text('${below ? average.floor() : average.round()}%',
              semanticsLabel: 'Average ${below ? average.floor() : average.round()} percent${below ? ', below the pass mark' : ''}',
              style: sheetText(20, weight: FontWeight.w800, color: below ? p.red : p.ink)),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuizScreen(quizId: q.quiz.id))),
    );
  }

  Widget _dateTile(BuildContext context, DateTime? d, DateTime t, bool marked) {
    final p = context.palette;
    final isToday = d == t;
    final top = d == null ? '' : isToday ? 'Today' : marked ? months[d.month - 1] : weekdays[d.weekday - 1];
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 46),
      child: d == null
          ? const SizedBox.shrink()
          : Column(mainAxisSize: MainAxisSize.min, children: [
              Text(top, style: sheetText(12, color: p.muted)),
              Text('${d.day}', style: sheetText(22, weight: FontWeight.w800, color: p.ink).copyWith(height: 1.1)),
            ]),
    );
  }
}

/// The quiz being scanned: its text opens the quiz, the button goes back to scanning its class.
class _InProgressCard extends StatelessWidget {
  const _InProgressCard(this.q, this.cls);

  final QuizSummary q;
  final ClassProgress cls;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    void open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    final what = cls.toCheck > 0 ? '${plural(cls.toCheck, 'sheet')} to check' : '${plural(cls.left, 'sheet')} left to scan';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
      child: Material(
        color: p.needsYou,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          MergeSemantics(
            child: InkWell(
              onTap: () => open(QuizScreen(quizId: q.quiz.id)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('IN PROGRESS',
                      semanticsLabel: 'In progress',
                      style: sheetText(13, weight: FontWeight.w700, color: p.ink).copyWith(letterSpacing: 0.78)),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(q.quiz.name,
                        style: sheetText(22, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.22, height: 1.2)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('${cls.name} · $what', style: sheetText(15, color: p.ink)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(spacing: 10, children: [
                      Expanded(
                        child: LinearProgressIndicator(
                          value: cls.total == 0 ? 0 : cls.scanned / cls.total,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          color: p.ink,
                          backgroundColor: p.ink.withValues(alpha: .22),
                          semanticsLabel: '${cls.scanned} of ${cls.total} sheets scanned',
                        ),
                      ),
                      ExcludeSemantics(
                        child: Text('${cls.scanned} / ${cls.total}', style: sheetText(14, weight: FontWeight.w700, color: p.ink)),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: FilledButton(
              onPressed: () => open(ScanScreen(quizId: q.quiz.id, classListId: cls.id)),
              child: const Text('Continue scanning'),
            ),
          ),
        ]),
      ),
    );
  }
}
