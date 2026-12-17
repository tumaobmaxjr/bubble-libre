import 'dart:async' show unawaited;
import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/import_csv.dart';
import '../data/quiz_data.dart';
import '../data/report.dart';
import '../theme.dart';
import '../widgets/class_dot.dart';
import '../widgets/gradebook_sheet.dart';
import '../widgets/mark_sheet.dart';
import '../widgets/student_filter.dart';
import '../widgets/tries_sheet.dart';
import '../widgets/page.dart';
import 'import_guide_screen.dart';
import 'new_class_screen.dart';
import '../data/class_dashboard.dart' show ColumnSort, classNumbers, defaultSort, markOf;
import 'class_dashboard/load.dart';
import 'class_dashboard/parts.dart';
import 'class_dashboard/quizzes_hard_tabs.dart';
import 'class_dashboard/students_tab.dart';
import 'class_dashboard/summary_card.dart';
import 'item_analysis_screen.dart';
import 'new_quiz_screen.dart';
import 'quiz_screen.dart';
import 'results_screen.dart';
import 'student_report_screen.dart';
import '../widgets/board_icons.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/quiz_form.dart' show FieldWithLabel;

/// Excel drops the leading zeros of IDs. Matching ignores them, so the warning only asks the teacher to look.
String shortIdWarning(int digits) => 'Some IDs have fewer than $digits digits, the length on the answer sheet. '
    'Excel may have dropped their leading zeros. They still match their sheets.';

/// The ID length the class's quizzes use, 6 when it has none.
Future<int> classIdDigits(AppDb db, int classListId) async {
  final quizzes = await db.quizzesOfClass(classListId);
  return quizzes.isEmpty ? 6 : quizzes.map(studentIdDigits).reduce(max);
}

/// The IDs of every class but [except], by class name: what an import checks its IDs against, to say which are also elsewhere.
Future<Map<String, Set<String>>> otherClassIds(AppDb db, {int? except}) async => {
      for (final c in await db.allClassLists())
        if (c.id != except) c.name: {for (final s in await db.studentsIn(c.id)) studentIdKey(s.studentId)},
    };

/// Opens the Excel import for a class that exists and adds what the teacher confirms there.
Future<void> importIntoClass(BuildContext context, AppDb db, int classListId, List<Student> existing) async {
  final removed = {for (final s in await db.studentsIn(classListId, includeRemoved: true)) if (s.removedAt != null) studentIdKey(s.studentId)};
  final digits = await classIdDigits(db, classListId);
  final others = await otherClassIds(db, except: classListId);
  if (!context.mounted) return;
  final list = await importExcel(context,
      removedIdKeys: removed, existingIdKeys: {for (final s in existing) studentIdKey(s.studentId)}, idDigits: digits, otherClasses: others);
  if (list == null || !context.mounted) return;
  await importStudents(context, db, classListId, existing, list);
}

/// From this many students on, an import shows that it is working.
const _bigList = 100;

/// Adds the students of [list] to the class. When every row went in, a message that goes away says so; else a dialog lists the rows to look at. An [existing] ID is not added twice;
/// a removed student's ID brings them back.
Future<void> importStudents(BuildContext context, AppDb db, int classListId, List<Student> existing, ParsedList list) async {
  final (:students, :problems) = list;
  final have = {for (final s in existing) studentIdKey(s.studentId)};
  final digits = await classIdDigits(db, classListId);
  if (!context.mounted) return;
  final already = [for (final s in students) if (have.contains(studentIdKey(s.studentId))) s.studentId];
  final fresh = [for (final s in students) if (!have.contains(studentIdKey(s.studentId))) s];
  final added = fresh.length;
  final short = fresh.any((s) => s.studentId.length < digits);
  // a big list takes a while: say so, instead of a frozen screen
  final progress = added >= _bigList;
  if (progress) {
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(spacing: 16, children: [
            const CircularProgressIndicator(),
            Expanded(child: Text('Adding ${plural(added, 'student')}…')),
          ]),
        ),
      ),
    ));
  }
  try {
    await db.addStudents(classListId, [for (final s in fresh) (studentId: s.studentId, name: s.name)]);
  } finally {
    if (progress && context.mounted) Navigator.of(context).pop();
  }
  already.addAll(problems.duplicates);
  if (!context.mounted) return;
  if (added > 0 && already.isEmpty && problems.isEmpty && !short) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported ${plural(added, 'student')}')));
    return;
  }
  await showImportResult(context, added: added, already: already, problems: problems, shortIdsThan: short ? digits : null);
}

/// What an import did with every row of the file.
Future<void> showImportResult(BuildContext context, {int added = 0, List<String> already = const [], required ImportProblems problems, int? shortIdsThan}) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(added == 0 ? 'No students imported' : 'Imported ${plural(added, 'student')}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            if (shortIdsThan != null) Text(shortIdWarning(shortIdsThan)),
            if (already.isNotEmpty) Text('Already on the list: ${already.join(', ')}'),
            for (final row in problems.emptyRows) Text('No ID in row $row'),
            for (final row in problems.badIds) Text('ID in row $row is not all digits'),
            for (final row in problems.noNames) Text('No name in row $row'),
            for (final e in problems.unreadable.entries) Text('Row ${e.key}: ${e.value}'),
            if (added == 0 && already.isEmpty && problems.isEmpty) const Text('The file has no students in it.'),
          ],
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );

/// One class: its latest quiz at a glance, then the Students, Quizzes and Hard questions tabs.
class ClassListScreen extends ConsumerStatefulWidget {
  const ClassListScreen({super.key, required this.classListId});

  final int classListId;

  @override
  ConsumerState<ClassListScreen> createState() => _ClassListScreenState();
}

class _ClassListScreenState extends ConsumerState<ClassListScreen> {
  int get classListId => widget.classListId;
  var _tab = 0;
  final _search = TextEditingController(); // the field is rebuilt with its tab: the text and the filter live here
  bool? _scores; // "Show scores" lasts this visit only; null follows the Setting
  var _filter = StudentFilter.all;
  ColumnSort _sort = defaultSort; // lasts this visit only
  // The quiz columns of the pinned header follow those of the rows.
  final _rows = ScrollController(), _headRow = ScrollController();

  @override
  void initState() {
    super.initState();
    _rows.addListener(() {
      if (_headRow.hasClients && _headRow.offset != _rows.offset) _headRow.jumpTo(_rows.offset.clamp(0, _headRow.position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _rows.dispose();
    _headRow.dispose();
    super.dispose();
  }

  void _push(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _openQuiz(QuizEntry e, {required bool results}) =>
      _push(results ? ResultsScreen(quizId: e.quiz.id, classListId: classListId) : QuizScreen(quizId: e.quiz.id));

  @override
  Widget build(BuildContext context) {
    final setting = ref.watch(showScoresProvider);
    // The rows' scroll view is gone while no student shows and comes back at 0: the header must come back with it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_headRow.hasClients) return;
      final to = _rows.hasClients ? _rows.offset : 0.0;
      if (_headRow.offset != to) _headRow.jumpTo(to.clamp(0, _headRow.position.maxScrollExtent));
    });
    return Live(
      load: (db) => loadDashboard(db, classListId),
      builder: (context, DashboardData data) {
        final p = context.palette;
        final scores = _scores ?? setting;
        final list = data.list, reports = data.reports, latest = data.latest;
        return Scaffold(
          appBar: AppBar(actions: [
            if (reports.isNotEmpty)
              IconButton(
                tooltip: 'Export gradebook',
                icon: BoardIcons.export(),
                onPressed: () => exportGradebook(context, ref, classListId: classListId),
              ),
            IconButton(
              tooltip: 'Edit class',
              icon: BoardIcons.pencil(),
              onPressed: () => _push(NewClassScreen(editing: list)),
            ),
            const SizedBox(width: 12),
          ]),
          bottomNavigationBar: const AppBottomBar(selected: 1),
          body: SafeArea(
            // The whole page scrolls; only the tabs and the table's header stay.
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(child: _header(context, data)),
              if (reports.isEmpty)
                SliverToBoxAdapter(child: _noStudents(context, list))
              else ...[
                if (latest != null) SliverToBoxAdapter(child: ClassSummaryCard(data, latest, onOpen: () => _openQuiz(latest, results: false))),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: PinnedBar(
                    extent: 14 + DashTabs.height(context),
                    child: Container(
                      color: p.paper,
                      padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
                      child: DashTabs(labels: const ['Students', 'Quizzes', 'Hard questions'], current: _tab, onPick: (i) => setState(() => _tab = i)),
                    ),
                  ),
                ),
                ...switch (_tab) {
                  0 => _students(context, data, scores),
                  1 => [
                      SliverList.list(children: quizzesTab(context, data,
                          onNew: () => _push(NewQuizScreen(initialClassId: classListId)),
                          // a quiz still being scanned opens the quiz; a Done one opens this class's results
                          onOpen: (e) => _openQuiz(e, results: e.summary.done(newerQuizExists: e.newerExists)))),
                    ],
                  _ => [
                      SliverList.list(children: hardTab(context, data,
                          onOpen: (e) => _push(ItemAnalysisScreen(quizId: e.quiz.id, classListId: classListId)))),
                    ],
                },
              ],
            ]),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, DashboardData data) {
    final p = context.palette;
    Widget count(BoardIcon icon, String text) => Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
          icon(size: 16, color: p.muted),
          Flexible(child: Text(text, style: sheetText(14, color: p.muted))),
        ]);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: gutter),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(spacing: 10, children: [
          ClassDot(data.list, size: 12),
          Expanded(child: Text(data.list.name, style: sheetText(26, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.52, height: 1.15))),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 22, top: 4),
          child: Wrap(spacing: 14, runSpacing: 2, children: [
            count(BoardIcons.people, plural(data.reports.length, 'student')),
            count(BoardIcons.doc, plural(data.quizCount, 'quiz', 'quizzes')),
          ]),
        ),
      ]),
    );
  }

  /// A class with nobody on it: students are added from Edit class.
  Widget _noStudents(BuildContext context, ClassList list) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const EmptyNote('No students yet'),
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
          child: OutlinedButton.icon(
            icon: BoardIcons.pencil(size: 18),
            label: const Text('Edit class'),
            onPressed: () => _push(NewClassScreen(editing: list)),
          ),
        ),
      ]);

  /// Tapped a heading: the sorted one reverses, another starts A to Z or lowest first.
  void _sortBy(int? scoreOf) => setState(() => _sort = (scoreOf: scoreOf, down: _sort.scoreOf == scoreOf && !_sort.down));

  List<Widget> _students(BuildContext context, DashboardData data, bool scores) {
    final shown = filterStudents(data.reports, _search.text, filter: _filter, sort: _sort);
    final searched = _search.text.trim().isNotEmpty;
    return [
      SliverToBoxAdapter(
        child: StudentControls(
          reports: data.reports,
          scores: scores,
          search: _search,
          onSearch: (_) => setState(() {}),
          onScores: () => setState(() {
            _scores = !scores;
            if (scores && _sort.scoreOf != null) _sort = defaultSort; // being hidden now
          }),
          filter: _filter,
          onFilter: (f) => setState(() => _filter = f),
        ),
      ),
      SliverPersistentHeader(
        pinned: true,
        delegate: PinnedBar(
          extent: StudentColumns.extent(context, data.quizzes, scores: scores),
          child: StudentColumns(data.quizzes, controller: _headRow, sort: _sort, onSort: _sortBy, scores: scores),
        ),
      ),
      SliverList.list(children: [
        ...studentRows(context,
            shown: shown,
            numbers: classNumbers(data.reports),
            scores: scores,
            controller: _rows,
            filter: _filter,
            searched: searched,
            onOpen: (r) => _push(StudentReportScreen(studentRowId: r.student.id)),
            onMark: (r, x) => showMarkSheet(context, ref.read(dbProvider), quiz: x.quiz, student: r.student, mark: markOf(x.result)),
            onTries: (r, x) => showTriesSheet(context, quizId: x.quiz.id, studentRowId: r.student.id)),
        if (_filter != StudentFilter.all || searched)
          FilterCount(
            shown: shown.length,
            total: data.reports.length,
            searched: searched,
            onShowAll: () => setState(() {
              _filter = StudentFilter.all;
              _search.clear();
            }),
          ),
        StudentLegend(
          scores: scores,
          rows: [for (final r in shown) ...r.rows],
          tries: shown.fold(0, (n, r) => r.rows.fold(n, (m, x) => x.tries > m ? x.tries : m)),
          percents: scores && shown.any((r) => r.rows.any((x) => x.asPercent)),
          zeros: scores && shown.any((r) => r.rows.any((x) => x.countsAsZero)),
        ),
      ]),
    ];
  }
}

/// Removing a student keeps their sheets and scores.
class RemoveStudentSheet extends ConsumerStatefulWidget {
  const RemoveStudentSheet(this.report, {super.key});

  final StudentReport report;

  @override
  ConsumerState<RemoveStudentSheet> createState() => _RemoveStudentSheetState();
}

class _RemoveStudentSheetState extends ConsumerState<RemoveStudentSheet> {
  var _removing = false;

  Future<void> _remove() async {
    if (_removing) return; // a double tap would pop the class under the sheet
    _removing = true;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(dbProvider).removeStudent(widget.report.student.id);
      nav.popUntil((route) => route is PageRoute); // only the sheet: the class stays open
    } catch (_) {
      _removing = false;
      messenger.showSnackBar(const SnackBar(content: Text('Could not remove the student. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final p = context.palette;
    final scanned = [for (final q in report.rows) if (q.sheetId != null) q.quiz.name];
    final n = scanned.length;
    final consequence = switch (n) {
      0 => 'They have no scanned sheets.',
      1 => 'Their sheet on ${scanned.single} stays, and so does its score. They leave the class list.',
      _ => 'Their $n sheets on ${joinNames(scanned)} stay, and so do their scores. They leave the class list.',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Remove ${lastFirst(report.student.name)}?', style: sheetTitle(p.ink)),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 16),
          child: Text(consequence, style: sheetText(16, color: p.ink).copyWith(height: 1.5)),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Keep this student')),
        const SizedBox(height: 8),
        DangerButton('Remove student', onPressed: _remove),
      ]),
    );
  }
}

/// Adds one student to the class, from Edit class.
class AddStudentSheet extends ConsumerStatefulWidget {
  const AddStudentSheet({super.key, required this.classListId});
  final int classListId;

  @override
  ConsumerState<AddStudentSheet> createState() => _AddStudentSheetState();
}

class _AddStudentSheetState extends ConsumerState<AddStudentSheet> {
  final _id = TextEditingController(), _name = TextEditingController();
  String? _error;
  String? _noticeFor; // the ID whose notice about a removed student was shown
  var _adding = false;

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_adding) return; // set at once: a second tap in the same frame must not reach the insert
    final id = _id.text.trim(), name = _name.text.trim();
    if (id.isEmpty || name.isEmpty) return setState(() => _error = 'Type the Student ID and the name.');
    _adding = true;
    final db = ref.read(dbProvider);
    final nav = Navigator.of(context);
    try {
      if ({for (final s in await db.studentsIn(widget.classListId)) studentIdKey(s.studentId)}.contains(studentIdKey(id))) {
        _adding = false;
        return setState(() => _error = '$id is already on this list.');
      }
      // this ID was a removed student's: adding it brings them back with their scores, so say so once before doing it
      final gone = studentWithId([for (final s in await db.studentsIn(widget.classListId, includeRemoved: true)) if (s.removedAt != null) s], id);
      if (gone != null && _noticeFor != id) {
        _adding = false;
        return setState(() {
          _noticeFor = id;
          _error = '$id was ${lastFirst(gone.name)}, who was removed. Adding it brings them back with their scores, under this name.';
        });
      }
      await db.addStudent(classListId: widget.classListId, studentId: id, name: name);
      nav.pop();
    } catch (_) {
      _adding = false;
      if (mounted) setState(() => _error = 'Could not save. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 26 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        Text('Add student', style: sheetTitle(p.ink)),
        FieldWithLabel('Student ID', child: TextField(
          controller: _id,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        )),
        FieldWithLabel('Name', child: TextField(
          controller: _name,
          decoration: const InputDecoration(hintText: 'Last name, First name'),
          textCapitalization: TextCapitalization.words,
          onSubmitted: (_) => _add(),
        )),
        if (_error != null) Text(_error!, style: sheetText(14, weight: FontWeight.w700, color: p.ink)),
        FilledButton(onPressed: _add, child: const Text('Add student')),
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ]),
    );
  }
}
