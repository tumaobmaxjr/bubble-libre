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
import '../widgets/charts.dart';
import '../widgets/class_dot.dart';
import '../widgets/highlight.dart';
import '../widgets/icon_count.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';
import '../widgets/swipe_actions.dart';
import 'import_guide_screen.dart';
import 'new_class_screen.dart';
import 'results_screen.dart';
import 'student_report_screen.dart';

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

/// Adds the students of [list] to the class and says what it did with every row. An [existing] ID is not added twice;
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
            if (already.isEmpty && problems.isEmpty) Text(added == 0 ? 'The file has no students in it.' : 'Every row was imported.'),
          ],
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );

/// One class: finding a student, each one's average and what is left to check, and the way to their report.
class ClassListScreen extends ConsumerStatefulWidget {
  const ClassListScreen({super.key, required this.classListId});

  final int classListId;

  @override
  ConsumerState<ClassListScreen> createState() => _ClassListScreenState();
}

class _ClassListScreenState extends ConsumerState<ClassListScreen> {
  int get classListId => widget.classListId;
  var _query = '';

  Future<void> _import(List<Student> existing) => importIntoClass(context, ref.read(dbProvider), classListId, existing);

  @override
  Widget build(BuildContext context) {
    final showScores = ref.watch(showScoresProvider);
    return Live(
      load: (db) async => (await db.getClassList(classListId), await classReports(db, classListId), (await db.quizzesOfClass(classListId)).length),
      builder: (context, (ClassList, List<StudentReport>, int) data) {
        final (list, reports, quizCount) = data;
        final p = context.palette;
        final latest = reports.firstOrNull?.latest;
        final students = [for (final r in reports) r.student];
        final shown = [for (final r in reports) if (matchesStudent(r.student, _query)) r];
        return Scaffold(
          appBar: AppBar(actions: [
            // The canvas has only Edit class; the way to the latest quiz's results is kept as an icon.
            if (latest != null)
              IconButton(
                tooltip: 'Results: ${latest.name}',
                icon: const Icon(Icons.bar_chart),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => ResultsScreen(quizId: latest.id, classListId: classListId))),
              ),
            IconButton(
              tooltip: 'Edit class',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NewClassScreen(editing: list))),
            ),
            const SizedBox(width: 6),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                      child: Row(spacing: 8, children: [
                        ClassDot(list),
                        Text('CLASS',
                            semanticsLabel: 'Class',
                            style: sheetText(13, weight: FontWeight.w700, color: p.muted).copyWith(letterSpacing: 0.78)),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                      child: Text(list.name, style: sheetText(30, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.3, height: 1.15)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                      child: Wrap(spacing: 14, children: [
                        IconCount(Icons.people_outline, '${reports.length}', label: plural(reports.length, 'student')),
                        IconCount(Icons.format_list_bulleted, plural(quizCount, 'quiz', 'quizzes'), label: plural(quizCount, 'quiz', 'quizzes')),
                      ]),
                    ),
                    if (reports.isEmpty)
                      const EmptyNote('No students yet')
                    else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                        child: TextField(
                          onChanged: (v) => setState(() => _query = v),
                          style: sheetText(16, color: p.ink),
                          decoration: InputDecoration(
                            hintText: 'Find a student by name or ID',
                            prefixIcon: Icon(Icons.search, size: 20, color: p.muted),
                            constraints: const BoxConstraints(minHeight: 48),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.outline)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.ink)),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                        child: Row(children: [
                          Expanded(child: Text('Student', style: sheetText(13, weight: FontWeight.w700, color: p.muted))),
                          if (showScores) Text('Average', style: sheetText(13, weight: FontWeight.w700, color: p.muted)),
                          if (showScores && latest != null)
                            Semantics(
                              label: 'Averages in red are below the pass mark (${latest.passPercent}%) of the latest quiz, ${latest.name}',
                              excludeSemantics: true,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: Text('<${latest.passPercent}%', style: sheetText(13, weight: FontWeight.w700, color: p.red)),
                              ),
                            ),
                          const SizedBox(width: 23), // under the chevrons
                        ]),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                        child: Text('Swipe a student left to remove them.', style: sheetText(13, color: p.muted)),
                      ),
                      if (shown.isEmpty)
                        const EmptyNote('No student matches.')
                      else
                        RuledList(rows: [for (final r in shown) _row(context, r, showScores)]),
                    ],
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                          onPressed: () => _import(students),
                          icon: const Icon(Icons.file_upload_outlined),
                          label: const Text('Import Excel')),
                    ),
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.add),
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => AddStudentDialog(classListId: classListId, taken: {for (final s in students) studentIdKey(s.studentId)}),
                        ),
                        label: const Text('Add student'),
                      ),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, StudentReport r, bool showScores) {
    final p = context.palette;
    final average = showScores ? r.average : null;
    final mark = r.latest?.passPercent ?? 0;
    final below = average != null && average < mark;
    final toCheck = r.rows.where((q) => q.result == ReportResult.toCheck).length;
    return SwipeActions(
      key: ValueKey(r.student.id),
      subject: r.student.name,
      actions: [('Remove', p.red, () => showPaperSheet(context, (_) => RemoveStudentSheet(r)))],
      child: RuledRow(
        title: Text(r.student.name, style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
        subtitle: Text(r.student.studentId),
        trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
          if (toCheck > 0)
            Semantics(
              label: '${plural(toCheck, 'sheet')} to check',
              excludeSemantics: true,
              child: Highlight(
                child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                  const Icon(Icons.flag_outlined, size: 14),
                  Text('$toCheck', style: sheetText(12, weight: FontWeight.w800)),
                ]),
              ),
            ),
          if (average != null)
            Text('${shownPercent(average, mark)}%',
                semanticsLabel: '${shownPercent(average, mark)}%${below ? ', below the pass mark' : ''}',
                style: sheetText(17, weight: FontWeight.w800, color: below ? p.red : p.ink)),
          Icon(Icons.chevron_right, size: 17, color: p.muted),
        ]),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentReportScreen(studentRowId: r.student.id))),
      ),
    );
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
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Remove ${report.student.name}?', style: sheetText(23, weight: FontWeight.w800, color: p.ink)),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 16),
          child: Text(consequence, style: sheetText(16, color: p.ink)),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Keep this student')),
        const SizedBox(height: 8),
        DangerButton('Remove student', onPressed: _remove),
      ]),
    );
  }
}

class AddStudentDialog extends ConsumerStatefulWidget {
  const AddStudentDialog({super.key, required this.classListId, required this.taken});
  final int classListId;
  final Set<String> taken; // by studentIdKey

  @override
  ConsumerState<AddStudentDialog> createState() => _AddStudentDialogState();
}

class _AddStudentDialogState extends ConsumerState<AddStudentDialog> {
  final _id = TextEditingController(), _name = TextEditingController();
  String? _error;
  String? _noticeFor; // the ID whose notice about a removed student was shown

  Future<void> _add() async {
    final id = _id.text.trim(), name = _name.text.trim();
    if (id.isEmpty || name.isEmpty) return setState(() => _error = 'Type the Student ID and the name.');
    if (widget.taken.contains(studentIdKey(id))) return setState(() => _error = '$id is already on this list.');
    final db = ref.read(dbProvider);
    // this ID was a removed student's: adding it brings them back with their scores, so say so once before doing it
    final gone = studentWithId([for (final s in await db.studentsIn(widget.classListId, includeRemoved: true)) if (s.removedAt != null) s], id);
    if (gone != null && _noticeFor != id) {
      return setState(() {
        _noticeFor = id;
        _error = '$id was ${gone.name}, who was removed. Adding it brings them back with their scores, under this name.';
      });
    }
    await db.addStudent(classListId: widget.classListId, studentId: id, name: name);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add student'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _id,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Student ID'),
          ),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
            onSubmitted: (_) => _add(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: sheetText(14, weight: FontWeight.w700)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _add, child: const Text('Add student')),
      ],
    );
  }
}
