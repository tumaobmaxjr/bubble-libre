import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/backup_reminder.dart';
import '../data/dates.dart';
import '../data/class_dashboard.dart' show doneOnHome;
import '../data/quiz_data.dart';
import 'class_dashboard/parts.dart' show ProgressPill;
import '../theme.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/backup_sheet.dart';
import '../widgets/search_field.dart';
import '../widgets/student_filter.dart' show listSortStrip;
import '../widgets/class_dot.dart';
import '../widgets/icon_count.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'new_class_screen.dart';
import 'new_quiz_screen.dart';
import 'quiz_screen.dart';
import 'results_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import '../widgets/board_icons.dart';
import '../widgets/status_pill.dart';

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
  var _order = ListOrder.changed, _down = true; // newest changed first, every time the screen opens

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async => (await quizSummaries(db), await db.firstSteps(), await db.backupState()),
      builder: (context, (List<QuizSummary>, ({bool student, bool sheet}), BackupState) data) {
        final (quizzes, first, backup) = data;
        final now = widget.today ?? DateTime.now();
        final card = _query.isEmpty ? inProgress(quizzes) : null;
        final q = _query.trim().toLowerCase();
        final sections = homeSections([for (final x in quizzes) if (x != card?.quiz && x.quiz.name.toLowerCase().contains(q)) x], _order, _down);
        final t = DateTime(now.year, now.month, now.day);
        return TitledPage(
          title: 'Quizzes',
          actions: [
            IconButton(
              tooltip: 'Settings',
              icon: BoardIcons.gear(),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
            IconButton(
              tooltip: 'Search quizzes',
              icon: BoardIcons.search(),
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) _query = '';
              }),
            ),
            IconButton(
              tooltip: 'New quiz',
              icon: BoardIcons.plus(),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NewQuizScreen())),
            ),
          ],
          body: quizzes.isEmpty && first.sheet // the steps are over, and there is no quiz to show
              ? const EmptyNote('No quizzes yet. Make one to print.')
              : SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 6),
                        child: SearchField(hint: 'Search', label: 'Search quizzes', autofocus: true, onChanged: (v) => setState(() => _query = v)),
                      ),
                    if (!first.sheet && q.isEmpty) _FirstSteps(student: first.student, quiz: quizzes.isNotEmpty),
                    if (card != null) _InProgressCard(card.quiz, card.cls),
                    if (!_searching && showBackupCard(backup, now)) _BackupCard(backup, now),
                    if (quizzes.isNotEmpty)
                      listSortStrip(
                          orders: ListOrder.values,
                          order: _order,
                          down: _down,
                          onChange: (o, d) => setState(() {
                      _order = o;
                      _down = d;
                    })),
                    if (sections.comingUp.isNotEmpty) ..._section(context, 'Coming up', sections.comingUp, t, quizzes, marked: false),
                    if (sections.done.isNotEmpty) ..._section(context, 'Marked', sections.done, t, quizzes, marked: true),
                    if (q.isNotEmpty && sections.comingUp.isEmpty && sections.done.isEmpty) const EmptyNote('No quiz matches.'),
                  ]),
                ),
        );
      },
    );
  }

  List<Widget> _section(BuildContext context, String heading, List<QuizSummary> rows, DateTime t, List<QuizSummary> all, {required bool marked}) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 22, gutter, 6),
          child: Text(heading, style: sheetText(14, weight: FontWeight.w700, color: context.palette.muted)),
        ),
        RuledList(rows: [for (final q in rows) _row(context, q, t, all, marked)]),
      ];

  Widget _row(BuildContext context, QuizSummary q, DateTime t, List<QuizSummary> all, bool marked) {
    final p = context.palette;
    return RuledRow(
      leading: _dateTile(context, q.day, t, marked),
      title: Text(q.quiz.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
      subtitle: _line(context, q, marked),
      // Home never shows a score. Every row has exactly one pill; No key is only ever in the meta line.
      trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
        if (q.toCheck > 0)
          ToCheckPill(q.toCheck, text: '${q.toCheck} to check')
        else if (q.sheets.isEmpty) // a quiz with sheets was printed, whatever the flag says
          q.quiz.printedAt == null ? StatusPill('Not printed', icon: BoardIcons.dashedCircle, muted: true) : const StatusChip(Status.notScanned, text: 'Not started')
        else if (q.quiz.retakeOf != null)
          const SizedBox.shrink() // a retake quiz has no progress of its own: its tries count with the original
        else if (q.quiz.keyJson != null && doneOnHome(q, all))
          const StatusChip(Status.done)
        else
          ProgressPill(q.latestClass?.scanned ?? 0, q.latestClass?.total ?? 0),
        if (!marked) BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
      ]),
      gap: 14,
      // Results is one class: a marked quiz with one class goes there, with several to the quiz to pick (exam D4)
      // Back from Results lands on the quiz, as the board draws it.
      onTap: () {
        final nav = Navigator.of(context);
        nav.push(MaterialPageRoute(builder: (_) => QuizScreen(quizId: q.quiz.id)));
        if (marked && q.classes.length == 1) {
          nav.push(MaterialPageRoute(builder: (_) => ResultsScreen(quizId: q.quiz.id, classListId: q.classes.single.id)));
        }
      },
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
        if (q.classes.isNotEmpty) ClassDots([for (final c in q.classes) c.list]),
        if (q.retakeLine case final line?)
          Text(line, style: style)
        else if (marked) ...[
          Text(n == 1 ? shortClassName(q.classNames.single) : plural(n, 'class', 'classes'), style: style),
          IconCount(BoardIcons.doc, '${q.own.length}', label: plural(q.own.length, 'sheet')),
        ] else
          IconCount(BoardIcons.list, '${q.questions}', label: plural(q.questions, 'question')),
        if (q.quiz.keyJson == null)
          IconCount(BoardIcons.key, 'No key', label: 'Answer key not set', color: p.red, weight: FontWeight.w700),
      ]),
    );
  }

  Widget _dateTile(BuildContext context, DateTime? d, DateTime t, bool marked) {
    final p = context.palette;
    final isToday = d == t;
    final top = d == null ? '' : isToday ? 'Today' : marked ? months[d.month - 1] : weekdays[d.weekday - 1];
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 40),
      child: d == null
          ? const SizedBox.shrink()
          : Column(mainAxisSize: MainAxisSize.min, children: [
              Text(top, style: sheetText(12, color: p.muted)),
              Text('${d.day}', style: sheetText(22, weight: FontWeight.w800, color: p.ink).copyWith(height: 1.1)),
            ]),
    );
  }
}

/// Home until the first sheet is saved: the three steps there, the next one's button filled.
class _FirstSteps extends ConsumerWidget {
  const _FirstSteps({required this.student, required this.quiz});

  /// Some class has a student; some quiz exists.
  final bool student, quiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final db = ref.read(dbProvider);
    void open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    final steps = <(String, String, String, bool, VoidCallback)>[
      ('Add your class', 'Import from Excel or type names and IDs.', 'Add class', student, () async {
        final classes = (await db.allClassLists()).length; // for the new class's colour
        if (context.mounted) open(NewClassScreen(classCount: classes));
      }),
      ('Make a quiz', 'Pick the number of questions and print the answer sheet.', 'New quiz', quiz, () => open(const NewQuizScreen())),
      ('Print, then scan', 'Students fill in the sheet. Then scan the stack with this phone.', 'Scan', false, () => openScanner(context, db)),
    ];
    final next = steps.indexWhere((s) => !s.$4);
    final buttonStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
      textStyle: WidgetStatePropertyAll(sheetText(15, weight: FontWeight.w700)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: const Eyebrow('Getting started', padding: EdgeInsets.only(bottom: 6))),
          for (final (i, (title, body, label, done, go)) in steps.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
              child: Semantics(
                container: true,
                label: done ? 'Step ${i + 1}, $title, done' : null,
                excludeSemantics: done,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: done ? p.ink : null, border: done ? null : Border.all(color: p.ink, width: 2)),
                    child: done
                        ? BoardIcons.check(size: 18, color: p.paper, stroke: 2.8)
                        : Text('${i + 1}', textScaler: TextScaler.noScaling, style: sheetText(15, weight: FontWeight.w800, color: p.ink)),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Semantics(header: true, child: Text(title, style: sheetText(17, weight: FontWeight.w700, color: done ? p.muted : p.ink))),
                      Padding(padding: const EdgeInsets.only(top: 2), child: Text(body, style: sheetText(14, color: p.muted).copyWith(height: 1.4))),
                      if (!done)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: i == next
                              ? FilledButton(style: buttonStyle, onPressed: go, child: Text(label))
                              : OutlinedButton(style: buttonStyle, onPressed: go, child: Text(label)),
                        ),
                    ]),
                  ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// A calm reminder that the newest sheets are only on this phone.
class _BackupCard extends ConsumerWidget {
  const _BackupCard(this.state, this.now);

  final BackupState state;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    const title = "Back up this week's scores";
    final body = backupCardBody(state, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          Semantics(
            container: true,
            label: '$title. $body',
            excludeSemantics: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(10)),
                child: BoardIcons.export(size: 20, color: p.ink),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  Text(title, style: sheetText(17, weight: FontWeight.w800, color: p.ink)),
                  Text(body, style: sheetText(14, color: p.ink).copyWith(height: 1.45)),
                ]),
              ),
            ]),
          ),
          Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: p.ink, textStyle: sheetText(14, weight: FontWeight.w700)),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref.read(dbProvider).setPref('backup_card_closed_at', now.toIso8601String());
                } catch (_) {
                  messenger.showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
                }
              },
              child: const Text('Not now'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 20), textStyle: sheetText(16, weight: FontWeight.w700)),
              onPressed: () => backUpToFile(context, ref),
              child: const Text('Back up now'),
            ),
          ]),
        ]),
      ),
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
      padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
      child: Material(
        color: p.soft,
        borderRadius: BorderRadius.circular(18),
        // top 6 and the 48 pill row make the board's 16 above the pills; the name's 48 box likewise keeps its text 6 under Scanning
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 28),
                  padding: const EdgeInsets.fromLTRB(9, 0, 11, 0),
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
                          child: ToCheckPill(cls.toCheck, text: '${cls.toCheck} to check', big: true),
                        ),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(height: 48),
            ]),
            Padding(padding: const EdgeInsets.only(top: 2), child: Align(alignment: AlignmentDirectional.centerStart, child: StatusPill('Scanning', icon: BoardIcons.halfCircle))),
            InkWell(
              onTap: () => open(QuizScreen(quizId: q.quiz.id)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 12),
                    child: Text(q.quiz.name, style: sheetText(24, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.24, height: 1.2)),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 0),
              child: Row(spacing: 14, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                    LinearProgressIndicator(
                      value: cls.total == 0 ? 0 : cls.scanned / cls.total,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                      color: p.ink,
                      backgroundColor: p.ink.withValues(alpha: .2),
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
                      fixedSize: const Size(60, 60), backgroundColor: p.ink, foregroundColor: context.scanGlyph),
                  icon: BoardIcons.scan(size: 28, stroke: 2.2),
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
