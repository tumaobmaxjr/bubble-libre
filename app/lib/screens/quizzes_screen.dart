import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/icon_count.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/highlight.dart';
import 'new_quiz_screen.dart';
import 'quiz_screen.dart';
import 'results_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';

/// Home: the quiz being scanned on a card, then every other quiz by date, Coming up then Marked.
class QuizzesScreen extends StatefulWidget {
  const QuizzesScreen({super.key, @visibleForTesting this.today});

  final DateTime? today;

  @override
  State<QuizzesScreen> createState() => _QuizzesScreenState();
}

class _QuizzesScreenState extends State<QuizzesScreen> {
  bool _searching = false;
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Live(
      load: quizSummaries,
      builder: (context, List<QuizSummary> quizzes) {
        final now = widget.today ?? DateTime.now();
        final card = _query.isEmpty ? inProgress(quizzes) : null;
        final q = _query.trim().toLowerCase();
        final sections = homeSections([for (final x in quizzes) if (x != card?.quiz && x.quiz.name.toLowerCase().contains(q)) x]);
        final t = DateTime(now.year, now.month, now.day);
        return TitledPage(
          title: 'Quizzes',
          actions: [
            IconButton(
              tooltip: 'Settings',
              iconSize: 26,
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
            IconButton(
              tooltip: 'Search quizzes',
              iconSize: 26,
              icon: const Icon(Icons.search),
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) _query = '';
              }),
            ),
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
                    if (_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
                        child: TextField(
                          autofocus: true,
                          onChanged: (v) => setState(() => _query = v),
                          style: sheetText(16, color: p.ink),
                          decoration: InputDecoration(
                            hintText: 'Search quizzes',
                            prefixIcon: Icon(Icons.search, size: 20, color: p.muted),
                            filled: true,
                            fillColor: p.soft,
                            constraints: const BoxConstraints(minHeight: 48),
                            contentPadding: const EdgeInsets.symmetric(vertical: 12),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: p.outline)),
                          ),
                        ),
                      ),
                    // Light in both themes: the card is yellow in both.
                    if (card != null) Theme(data: bubbleLibreTheme(), child: _InProgressCard(card.quiz, card.cls)),
                    if (sections.comingUp.isNotEmpty) ..._section(context, 'Coming up', sections.comingUp, t, marked: false),
                    if (sections.done.isNotEmpty) ..._section(context, 'Marked', sections.done, t, marked: true),
                    if (q.isNotEmpty && sections.comingUp.isEmpty && sections.done.isEmpty) const EmptyNote('No quiz matches.'),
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
    return RuledRow(
      leading: _dateTile(context, q.day, t, marked),
      title: Text(q.quiz.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
      subtitle: _line(context, q, marked),
      // Home never shows a score: a marked quiz says Done or what is left to check.
      trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
        if (marked)
          q.toCheck > 0
              ? Highlight(child: Text('${q.toCheck} to check', style: sheetText(12, weight: FontWeight.w800)))
              : Text(q.quiz.keyJson == null ? 'No key' : 'Done', style: sheetText(13, weight: FontWeight.w700, color: p.muted)),
        Icon(Icons.chevron_right, size: 18, color: p.muted),
      ]),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuizScreen(quizId: q.quiz.id))),
    );
  }

  /// Dots, then the questions and what is missing, or the class and its sheets once marked.
  Widget _line(BuildContext context, QuizSummary q, bool marked) {
    final p = context.palette;
    final n = q.classNames.length;
    final style = sheetText(13, color: p.muted);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ClassDots([for (final c in q.classes) c.list]),
        if (marked) ...[
          Text(n == 1 ? shortClassName(q.classNames.single) : plural(n, 'class', 'classes'), style: style),
          IconCount(Icons.description_outlined, '${q.sheets.length}', label: plural(q.sheets.length, 'sheet')),
        ] else ...[
          IconCount(Icons.format_list_bulleted, '${q.questions}', label: plural(q.questions, 'question')),
          if (q.quiz.printedAt == null)
            IconCount(Icons.print_outlined, 'Not printed', label: 'Not printed yet')
          else if (q.quiz.keyJson == null)
            IconCount(Icons.vpn_key_outlined, 'No key', label: 'Answer key not set', color: p.red, weight: FontWeight.w700),
        ],
      ]),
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

/// The quiz being scanned: its name opens the quiz, the pill opens what to check, the camera goes back to scanning.
class _InProgressCard extends StatelessWidget {
  const _InProgressCard(this.q, this.cls);

  final QuizSummary q;
  final ClassProgress cls;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    void open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    final check = '${plural(cls.toCheck, 'sheet')} to check';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
      child: Material(
        color: p.needsYou,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                    ClassDot(cls.list),
                    Flexible(child: Text(cls.name, style: sheetText(13, weight: FontWeight.w700, color: p.ink))),
                  ]),
                ),
              ),
              if (cls.toCheck > 0)
                Semantics(
                  button: true,
                  label: check,
                  excludeSemantics: true,
                  child: Tooltip(
                    message: check,
                    excludeFromSemantics: true,
                    child: InkWell(
                      onTap: () => open(ResultsScreen(quizId: q.quiz.id, classListId: cls.id)),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(999)),
                            child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
                              Icon(Icons.flag_outlined, size: 14, color: p.paper),
                              Text('${cls.toCheck}', style: sheetText(13, weight: FontWeight.w800, color: p.paper)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(height: 48),
            ]),
            InkWell(
              onTap: () => open(QuizScreen(quizId: q.quiz.id)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Align(alignment: AlignmentDirectional.centerStart, child: Text(q.quiz.name,
                    style: sheetText(24, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.24, height: 1.2)),
              ),
            ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(spacing: 14, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                    LinearProgressIndicator(
                      value: cls.total == 0 ? 0 : cls.scanned / cls.total,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                      color: p.ink,
                      backgroundColor: p.ink.withValues(alpha: .22),
                      semanticsLabel: '${cls.scanned} of ${cls.total} sheets scanned',
                    ),
                    ExcludeSemantics(
                      child: Text('${cls.scanned} / ${cls.total} scanned', style: sheetText(14, weight: FontWeight.w700, color: p.ink)),
                    ),
                  ]),
                ),
                IconButton.filled(
                  tooltip: 'Continue scanning ${cls.name}',
                  iconSize: 28,
                  style: IconButton.styleFrom(
                      fixedSize: const Size(60, 60), backgroundColor: p.ink, foregroundColor: p.needsYou),
                  icon: const Icon(Icons.document_scanner_outlined),
                  onPressed: () => open(ScanScreen(quizId: q.quiz.id, classListId: cls.id)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
