import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/db.dart';
import '../data/export_csv.dart';
import '../data/quiz_data.dart';
import '../data/class_dashboard.dart' show ColumnSort, classNumbers, defaultSort, sortStudents;
import '../data/report.dart' show StudentReport, classReports, questionsOf;
import '../data/stats.dart';
import '../data/tries.dart';
import '../theme.dart';
import '../widgets/item_analysis_row.dart';
import '../widgets/charts.dart';
import '../widgets/class_dot.dart';
import '../widgets/mark_sheet.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import 'check_screen.dart';
import 'class_dashboard/students_tab.dart' show numWidth;
import 'class_dashboard/load.dart' show itemAnalysisOrEmpty;
import 'item_analysis_screen.dart';
import 'key_screen.dart';
import 'scan_screen.dart';
import 'student_sheet_screen.dart';
import '../widgets/board_icons.dart';
import '../widgets/status_pill.dart';
import '../widgets/type_score_sheet.dart' show typedReasons;
import '../widgets/student_filter.dart';
import '../widgets/tries_sheet.dart';

/// Results export one class at a time: opens the only class with sheets, or asks which of [classes].
Future<void> openResultsToExport(BuildContext context, int quizId, List<ClassProgress> classes) async {
  final nav = Navigator.of(context);
  final classListId = classes.length == 1
      ? classes.single.id
      : await showDialog<int>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Export which class?'),
            children: [
              for (final c in classes)
                SimpleDialogOption(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  onPressed: () => Navigator.pop(context, c.id),
                  child: Text(c.name),
                ),
            ],
          ),
        );
  if (classListId != null) {
    nav.push(MaterialPageRoute(builder: (_) => ResultsScreen(quizId: quizId, classListId: classListId)));
  }
}

/// A row of the list, with what it sorts on.
typedef _Listed = ({String? name, String id, num? score, Widget row});

/// The class's gradebook for one quiz, and Export.
class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, required this.quizId, required this.classListId, this.overScanner = false});

  final int quizId;
  final int classListId;

  /// Opened from the scanner: Back returns to it, so there is no Scan button. Two never open the camera.
  final bool overScanner;

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  var _filter = StudentFilter.all;
  ColumnSort _sort = defaultSort; // lasts this visit only
  bool? _reveal; // "Show / Hide scores" lasts this visit only; null follows the setting
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Tapped a heading: the sorted one reverses, another starts A to Z or lowest first. [score] is this quiz's id.
  void _sortBy(int? score) => setState(() => _sort = (scoreOf: score, down: _sort.scoreOf == score && !_sort.down));

  Future<void> _save(Quiz quiz, Quiz root, ClassList list, List<SheetView> sheets, List<SheetView> tries) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = '${quiz.name}, ${list.name}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    try {
      final status = await ref.read(shareCsvProvider)(resultsCsv(sheets, templateOf(quiz), family: tries, rule: root.retakeRule), '$name.csv');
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
        final quiz = (await db.getQuiz(widget.quizId))!;
        // Results are of the family: the original, its retake quizzes, one row per student. Marks and the rule live on the original.
        final root = quiz.retakeOf == null ? quiz : (await db.getQuiz(quiz.retakeOf!)) ?? quiz;
        final tries = await triesOfQuiz(db, root, classListId: widget.classListId);
        return (
          quiz,
          root,
          await db.getClassList(widget.classListId),
          tries,
          [for (final s in await db.studentsIn(widget.classListId)) if (wasOnList(root, s, tries)) s], // a later joiner is not Missed
          await db.marksFor(root.id),
          {for (final q in [root, ...await db.retakesOf(root.id)]) q.id: questionsOf(q)}, // to tell a try of another length
          await keysOf(db, quiz),
          await classReports(db, widget.classListId), // the Students tab's numbers, and who is Missed
        );
      },
      builder: (context, (Quiz, Quiz, ClassList, List<SheetView>, List<Student>, Map<int, String>, Map<int, int>, QuizKeys, List<StudentReport>) data) {
        final (quiz, root, list, tries, allStudents, marks, sizes, keys, reports) = data;
        final numbers = classNumbers(reports);
        final ofQuiz = {for (final r in reports) r.student.id: r.rows.where((x) => x.quiz.id == root.id).firstOrNull};
        // Missed students who count as 0, as their summaries say
        final zeros = ofQuiz.values.where((x) => x?.countsAsZero ?? false).length;
        final p = context.palette;
        final bool scores = _reveal ?? ref.watch(showScoresProvider);
        final v = resultsOf(tries, allStudents, marks, root.retakeRule);
        final sheets = [for (final t in tries) if (t.row.quizId == quiz.id) t]; // the CSV: this quiz's own sheets, on its own questions
        final most = hardestOfSets(itemAnalysisOrEmpty(keys, sheets));
        final st = classStats(v.counted, root.passPercent, zeros: zeros);
        final matched = v.scanned, students = v.students, marked = v.marked, missing = v.missing;
        // a typed result is not a scan: it is said after the count, so a quiz everyone has a result for doesn't look unfinished
        final typed = typedOnly(studentsWithResult(tries), scannedStudents(tries));
        final q = foldName(_search.text.trim());
        bool found(String name, String id) => foldName(name).contains(q) || id.contains(q);
        final checking = [for (final r in v.rows) if (r.check != null) r]; // the To check filter's rows
        // a sheet no student owns yet is not a student: it is listed on its own, outside "of N students"
        final studentRows = v.rows.where((r) => r.shown.student != null).length;
        final total = studentRows + missing.length + marked.length;
        final toCheck = tries.where((s) => s.toCheck > 0).length; // sheets, as Home and the dashboard count; the rows are students
        return Scaffold(
          appBar: AppBar(actions: [
            IconButton(
              tooltip: 'Answer key and print',
              icon: BoardIcons.key(),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: widget.quizId))),
            ),
            IconButton(
              tooltip: 'Export results',
              icon: BoardIcons.export(),
              onPressed: sheets.isEmpty ? null : () => _save(quiz, root, list, sheets, tries),
            ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Eyebrow('Results', padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                      child: Text(quiz.name, style: pageTitle(p.ink)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                      child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Container(
                          constraints: const BoxConstraints(minHeight: 30),
                          padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
                          decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                            ClassDot(list),
                            Flexible(child: Text(list.name, style: sheetText(14, weight: FontWeight.w700, color: p.ink))),
                          ]),
                        ),
                        Semantics(
                          label: '$matched of ${students.length} sheets scanned${typed > 0 ? ', $typed typed' : ''}',
                          excludeSemantics: true,
                          child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
                            BoardIcons.scan(size: 16, color: p.muted),
                            Text('$matched/${students.length}${typedSuffix(typed)}', style: sheetText(14, color: p.muted)),
                          ]),
                        ),
                      ]),
                    ),
                    if (quiz.retakeOf != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                        child: Text('With ${root.name}: every try counts there.', style: sheetText(14, color: p.muted)),
                      ),
                    if (tries.isNotEmpty) _strip(context, root, st, checking, toCheck, quiz),
                    if (zeros > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 0),
                        child: Text('Missed counts as 0 in the average. Mark Excused if there was a good reason.', style: sheetText(13, color: p.muted).copyWith(height: 1.45)),
                      ),
                    if (st.counted > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
                        child: ScoreBands(bands: st.resultBands, passPercent: root.passPercent),
                      ),
                    if (most != null)
                      ItemAnalysisRow(
                        most: most,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ItemAnalysisScreen(quizId: quiz.id, classListId: widget.classListId, set: most.set))),
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(gutter, most == null ? 6 : 14, gutter, 0),
                      child: SearchScoresRow(
                        search: _search,
                        onSearch: (_) => setState(() {}),
                        scores: scores,
                        onScores: () => setState(() {
                          _reveal = !scores;
                          if (scores && _sort.scoreOf != null) _sort = defaultSort; // being hidden now
                        }),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                      child: StudentFilterTrack(
                        all: total,
                        toCheck: checking.length,
                        missing: missing.length,
                        selected: _filter,
                        onChanged: (f) => setState(() => _filter = f),
                      ),
                    ),
                    Builder(builder: (_) {
                      final onHere = {for (final t in tries) if (t.row.quizId == quiz.id && t.student != null) t.student!.id}; // who has a try on this very quiz
                      _Listed scanned(ResultRow r) => (
                            name: r.shown.student?.name,
                            id: r.shown.studentId,
                            score: r.check == null && !r.noKey ? r.shown.percent : null,
                            row: _row(context, quiz, r, root, scores, sizes, numbers[r.shown.student?.id], onHere),
                          );
                      // Missed only once the class's quiz is Done, when it counts as 0; before that the sheet may still come
                      _Listed unscanned(Student s, String? mark) {
                        final missed = mark == null && (ofQuiz[s.id]?.countsAsZero ?? false);
                        return (
                          name: s.name,
                          id: s.studentId,
                          score: missed ? 0 : null, // a Missed counts as 0 in the average, so it sorts as 0
                          row: _markRow(context, root, s, mark, numbers[s.id], missed: missed),
                        );
                      }
                      List<Widget> sorted(Iterable<_Listed> list) => [for (final x in sortStudents(list, _sort, (x) => (name: x.name, score: x.score))) x.row];
                      final without = [for (final s in missing) if (found(s.name, s.studentId)) unscanned(s, null)];
                      final excused = [for (final s in marked) if (found(s.name, s.studentId)) unscanned(s, marks[s.id])];
                      List<Widget> listed(bool Function(ResultRow) test) => sorted([
                            for (final r in switch (_filter) { StudentFilter.all => v.rows, StudentFilter.toCheck => checking, StudentFilter.missing => const <ResultRow>[] })
                              if (test(r) && found(r.shown.name, r.shown.studentId)) scanned(r)
                          ]);
                      final rows = _filter == StudentFilter.all
                          ? sorted([for (final r in v.rows) if (r.shown.student != null && found(r.shown.name, r.shown.studentId)) scanned(r), ...without, ...excused])
                          : _filter == StudentFilter.toCheck ? listed((r) => r.shown.student != null) : sorted(without);
                      // sheets with no student: the newest scan first, each with its time, to tell them apart (owner, 2026-12-09)
                      final unowned = [
                        for (final r in [
                          for (final r in switch (_filter) { StudentFilter.all => v.rows, StudentFilter.toCheck => checking, StudentFilter.missing => const <ResultRow>[] })
                            if (r.shown.student == null && found(r.shown.name, r.shown.studentId)) r
                        ]..sort((a, b) => b.shown.row.createdAt.compareTo(a.shown.row.createdAt)))
                          scanned(r).row
                      ];
                      Widget heading(String text) => Padding(
                            padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 6),
                            child: Text(text, style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
                          );
                      // under Missing, the excused and exempt have a section of their own
                      final markedRows = _filter == StudentFilter.missing ? sorted(excused) : const <Widget>[];
                      final searched = _search.text.trim().isNotEmpty;
                      Widget header() => _columns(context, quiz.id, scores);
                      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (rows.isNotEmpty) ...[header(), RuledList(rows: rows)],
                        if (markedRows.isNotEmpty) ...[heading('Excused or exempt · ${markedRows.length}'), RuledList(rows: markedRows)],
                        if (unowned.isNotEmpty) ...[heading('Sheets with no student · ${unowned.length}'), RuledList(rows: unowned)],
                        if (rows.isEmpty && markedRows.isEmpty && unowned.isEmpty) EmptyNote(emptyFilterNote(_filter, searched: searched, all: 'No sheets yet.')),
                        if (_filter != StudentFilter.all || searched)
                          FilterCount(
                            shown: rows.length + markedRows.length, // what the screen lists, the Excused or exempt section too
                            total: total,
                            searched: searched,
                            onShowAll: () => setState(() {
                              _filter = StudentFilter.all;
                              _search.clear();
                            }),
                          ),
                      ]);
                    }),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 20),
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
              ),
              if (!widget.overScanner)
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                  padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 26),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(textStyle: sheetText(17, weight: FontWeight.w700)),
                    icon: BoardIcons.scan(size: 24, color: context.scanGlyph, stroke: 2.2),
                    label: const Text('Scan'),
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => ScanScreen(quizId: widget.quizId, classListId: widget.classListId))),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }

  /// Average, passed out of the sheets with a final score, and sheets to check.
  Widget _strip(BuildContext context, Quiz quiz, ClassStats st, List<ResultRow> checking, int toCheck, Quiz viewed) {
    final p = context.palette;
    final big = sheetText(26, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.52);
    final mps = st.mps;
    Widget cell(String label, BoardIcon icon, Widget value, {EdgeInsets padding = const EdgeInsets.fromLTRB(10, 11, 10, 11)}) => MergeSemantics(
          child: Padding(
            padding: padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
              Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                icon(size: 14, color: p.muted),
                Flexible(child: Text(label, style: sheetText(12, color: p.muted))),
              ]),
              value,
            ]),
          ),
        );
    final say = '${plural(toCheck, 'sheet')} to check';
    final none = Text('—', semanticsLabel: 'None yet', style: big);
    final check = cell(
      'Check',
      BoardIcons.flag,
      Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$toCheck', style: big),
        if (toCheck > 0) BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
      ]),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 18, gutter, 0),
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: cell(
              'Average',
              BoardIcons.bars,
              mps == null ? none : AverageText(mps, passPercent: quiz.passPercent, size: 26),
              padding: const EdgeInsets.fromLTRB(0, 11, 10, 11),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          Expanded(
            child: cell(
              'Passed',
              BoardIcons.circleCheck,
              mps == null
                  ? none
                  : Text.rich(
                      TextSpan(text: '${st.passed}', children: [
                        TextSpan(text: '/${st.counted}', style: sheetText(15, color: p.muted)),
                      ]),
                      style: big,
                    ),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: p.hairline),
          Expanded(
            child: toCheck == 0
                ? Semantics(label: '0 sheets to check', excludeSemantics: true, child: check)
                : Tooltip(
                    message: say,
                    excludeFromSemantics: true,
                    child: Semantics(
                      button: true,
                      label: say,
                      excludeSemantics: true,
                      child: InkWell(
                        // the Check screen goes through one quiz's scans: a try on a retake quiz, or a typed score, is checked from its row
                        onTap: checking.every((r) => r.check!.row.quizId == viewed.id && !r.check!.typed)
                            ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckScreen(quizId: widget.quizId, classListId: widget.classListId)))
                            : () => setState(() => _filter = StudentFilter.toCheck),
                        child: check,
                      ),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }

  /// The list's column header: No. and Student are one heading, Score another while scores are shown. With big text No. is on a line above Student.
  Widget _columns(BuildContext context, int quizId, bool scores) {
    final student = SortHeading(
      name: 'Student',
      kind: SortKind.name,
      sorted: _sort.scoreOf == null,
      down: _sort.down,
      onTap: () => _sortBy(null),
      builder: (style, arrow) {
        final number = SizedBox(width: numWidth(context), child: Text('No.', textAlign: TextAlign.right, style: style));
        final name = Row(mainAxisSize: MainAxisSize.min, children: [Text('Student', style: style), ?arrow]);
        return largeText(context)
            ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [number, name])
            : Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [number, name]);
      },
    );
    final score = Padding(
      padding: const EdgeInsets.only(right: 29), // clear of the chevrons
      child: SortHeading(
        name: 'Score',
        kind: SortKind.score,
        sorted: _sort.scoreOf == quizId,
        down: _sort.down,
        onTap: scores ? () => _sortBy(quizId) : null,
        alignment: Alignment.centerRight,
        builder: (style, arrow) => Row(mainAxisSize: MainAxisSize.min, children: [Text('Score', style: style), ?arrow]),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
      child: Row(children: [Expanded(child: student), score]),
    );
  }

  /// A row of the list: the class number (– for nobody on the list), who, and [end] for where they stand. On a narrow row [end]
  /// goes under the name.
  Widget _studentRow(
    BuildContext context, {
    required int? number,
    required String name,
    required String id,
    String? set,
    required String say,
    required List<Widget> end,
    required VoidCallback onTap,
    String? tapHint,
    Map<CustomSemanticsAction, VoidCallback>? actions,
  }) {
    final p = context.palette;
    return Semantics(
      container: true,
      button: true,
      label: '${number == null ? '' : '$number. '}$name, ID $id${set == null ? '' : ', Set $set'}. $say',
      onTap: onTap,
      onTapHint: tapHint,
      customSemanticsActions: actions,
      excludeSemantics: true,
      child: LayoutBuilder(builder: (context, box) {
        final narrow = box.maxWidth < 320;
        Widget status(CrossAxisAlignment side) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: side, children: end);
        return RuledRow(
          gap: 8,
          vertical: 11,
          leading: SizedBox(
            width: numWidth(context),
            child: Text('${number ?? '–'}', key: const ValueKey('no'), textAlign: TextAlign.right, style: sheetText(12, weight: FontWeight.w700, color: p.muted, tabular: true)),
          ),
          title: Text(name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            if (set == null)
              Text(id, style: sheetText(12, color: p.muted, tabular: true))
            else
              Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(id, style: sheetText(12, color: p.muted, tabular: true)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                  decoration: ShapeDecoration(shape: StadiumBorder(side: BorderSide(color: p.outline))),
                  child: Text('Set $set', style: sheetText(12, weight: FontWeight.w700, color: p.ink)),
                ),
              ]),
            if (narrow) status(CrossAxisAlignment.start),
          ]),
          trailing: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
              if (!narrow) Flexible(child: status(CrossAxisAlignment.end)),
              BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
            ]),
          ),
          onTap: onTap,
        );
      }),
    );
  }

  /// A student with no try: the row opens the mark sheet. Marks live on the original, [root], whichever quiz of the family this is.
  Widget _markRow(BuildContext context, Quiz root, Student s, String? mark, int? number, {required bool missed}) {
    final status = mark != null ? markStatus(mark) : missed ? Status.missed : Status.notScanned;
    return _studentRow(
      context,
      number: number,
      name: lastFirst(s.name),
      id: s.studentId,
      say: switch (status) { Status.missed => 'Missed', Status.notScanned => 'Not scanned', _ => markLabel(mark!) },
      tapHint: 'Mark excused or exempt',
      end: [StatusChip(status)],
      onTap: () => showMarkSheet(context, ref.read(dbProvider), quiz: root, student: s, mark: mark),
    );
  }

  /// One student: the try that counts, To check if a try waits, and "N tries" when there are more. The row opens that sheet.
  Widget _row(BuildContext context, Quiz viewed, ResultRow r, Quiz root, bool scores, Map<int, int> sizes, int? number, Set<int> onHere) {
    final passPercent = root.passPercent;
    final p = context.palette;
    final s = r.shown, check = r.check;
    final score = check == null ? s.score : null, percent = check == null ? s.percent : null, student = s.student;
    final below = percent != null && percent < passPercent;
    // the counted try is on a retake quiz of another length: its count can't share a list with the rest, so a percent, as in the cell
    final asPercent = s.row.quizId != root.id && sizes[s.row.quizId] != sizes[root.id];
    final id = [s.studentId.isEmpty ? 'No Student ID' : s.studentId, if (student == null) scannedLabel(s.row.createdAt)].join(' · ');
    final removed = student?.removedAt != null, moved = s.row.movedFrom != null;
    final shown = percent == null ? null : shownPercent(percent, passPercent);
    final word = below ? 'Below' : 'Passed';
    final reason = typedReasons[s.typedReason];

    final String say;
    final Widget result;
    if (check != null) {
      say = '${check.toCheck} to check';
      result = const StatusChip(Status.toCheck);
    } else if (r.noKey || score == null) {
      say = 'No key yet';
      result = const StatusPill('No key yet', strong: true, muted: true);
    } else if (!scores) {
      say = s.typed ? 'Typed' : 'Scanned';
      result = s.typed ? const SizedBox.shrink() : Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
        BoardIcons.check(size: 15, color: p.muted, stroke: 2.4),
        Text('Scanned', style: sheetText(13, weight: FontWeight.w700, color: p.muted)),
      ]);
    } else {
      final max = fmtNum(s.grade!.maxScore);
      say = [
        if (!asPercent) '${fmtNum(score)} of $max',
        if (shown != null) ...['$shown%', word.toLowerCase()],
      ].join(', ');
      final ink = below ? p.red : p.ink;
      result = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text.rich(
          asPercent
              ? TextSpan(text: '$shown%')
              : TextSpan(text: fmtNum(score), children: [TextSpan(text: '/$max', style: sheetText(13, weight: FontWeight.w700, color: p.muted))]),
          style: sheetText(20, weight: FontWeight.w800, tabular: true, color: ink),
        ),
        if (shown != null)
          Text(asPercent ? word : '$shown% · $word', style: sheetText(12, weight: FontWeight.w700, tabular: true, color: below ? p.red : p.passed)),
      ]);
    }

    final more = student != null && r.tries > 1;
    void tries() => showTriesSheet(context, quizId: viewed.id, studentRowId: student!.id);
    final sheet = check ?? s;
    return _studentRow(
      context,
      number: number,
      name: s.name,
      id: id,
      set: sheet.set,
      say: '${[if (removed) 'Removed', if (moved) 'Moved here', say, if (s.typed && (say != 'Typed' || reason != null)) [if (say != 'Typed') 'typed', ?reason].join(', '), if (more) '${r.tries} tries'].join('. ')}. Opens the sheet',
      actions: more ? {CustomSemanticsAction(label: 'Show ${r.tries} tries'): tries} : null,
      end: [
        // the pills wrap onto a second line at big text
        Wrap(spacing: 6, runSpacing: 4, alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (removed) const StatusPill('Removed', strong: true, muted: true),
          if (moved) StatusPill('Moved here', icon: BoardIcons.arrowRight, strong: true),
          result,
        ]),
        if (s.typed) TypedTag(reason: reason),
        // on a retake quiz, a student whose tries are on another quiz of the family can have a typed result on this one
        if (viewed.retakeOf != null && student != null && !onHere.contains(student.id))
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: sheetText(13, weight: FontWeight.w700)),
            onPressed: () => showMarkSheet(context, ref.read(dbProvider), quiz: viewed, student: student, summary: false, typeOnly: true),
            child: Semantics(label: 'Type a result for ${lastFirst(student.name)} on ${viewed.name}', excludeSemantics: true, child: const Text('Type result')),
          ),
        if (more) TriesMark(r.tries, size: 13, onTap: tries),
      ],
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentSheetScreen(quizId: sheet.row.quizId, sheetId: sheet.row.id))),
    );
  }
}
