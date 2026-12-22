import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/dates.dart';
import '../data/db.dart';
import '../data/grade.dart';
import '../data/quiz_data.dart';
import '../data/tries.dart' show sheetsOfStudent;
import '../engine/engine.dart' show Flag;
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/board_icons.dart';
import '../widgets/class_dot.dart';
import '../widgets/page.dart';
import '../widgets/remove_sheet_dialog.dart';
import '../widgets/status_pill.dart';
import '../widgets/zoom_screen.dart';
import '../widgets/type_score_sheet.dart';
import 'check_screen.dart';
import 'scan_screen.dart';
import 'student_report_screen.dart';
import 'type_answers_screen.dart';

/// One student's sheet: the photo, right and wrong, and each open check fixed on this page. Nothing is
/// written until Save and re-score; leaving first changes nothing.
class StudentSheetScreen extends ConsumerStatefulWidget {
  const StudentSheetScreen({super.key, required this.quizId, required this.sheetId});

  final int quizId;
  final int sheetId;

  @override
  ConsumerState<StudentSheetScreen> createState() => _StudentSheetScreenState();
}

class _StudentSheetScreenState extends ConsumerState<StudentSheetScreen> {
  /// Question id -> the choice the teacher made here (null: leave blank). Not saved yet.
  final _held = <String, Object?>{};
  var _busy = false;

  Future<void> _save(SheetView s) async {
    if (_busy || _held.isEmpty) return;
    _busy = true;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final resolved = jsonDecode(s.row.resolvedJson) as Map<String, dynamic>..addAll(_held);
      await ref.read(dbProvider).setResolved(s.row.id, jsonEncode(resolved));
      nav.pop();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
    } finally {
      _busy = false;
    }
  }

  /// Removes the sheet after the confirm; pops with true, so the scanner below can forget it, and the snackbar of the
  /// root messenger shows on the screen underneath.
  Future<void> _remove(SheetView s) async {
    final db = ref.read(dbProvider);
    final nav = Navigator.of(context);
    if (await removeSheet(context, db, s, quizId: widget.quizId)) nav.pop(true);
  }

  /// Deletes a typed result after the confirm; the student goes back to Not scanned or Missed.
  Future<void> _deleteTyped(SheetView s) async {
    final db = ref.read(dbProvider);
    final nav = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final student = s.student;
    final others = student == null ? 0 : (await sheetsOfStudent(db, widget.quizId, student.id)).where((r) => r.id != s.row.id).length;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this typed result?'),
        content: Text(others > 0
            ? 'You can type it again. The other ${others == 1 ? 'try stays' : '$others tries stay'}.'
            : 'The student goes back to Not scanned or Missed. You can type it again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.palette.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.deleteSheet(s.row.id);
      messenger.showSnackBar(const SnackBar(content: Text('Typed result deleted.')));
      nav.pop(true);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't delete it. Try again.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!;
        final sheets = await sheetViews(db, quiz);
        final s = sheets.where((s) => s.row.id == widget.sheetId).firstOrNull;
        // a retake quiz's sheet passes or not by its original's pass mark, as on Results
        final pass = quiz.retakeOf == null ? quiz.passPercent : (await db.getQuiz(quiz.retakeOf!))?.passPercent ?? quiz.passPercent;
        return (await keysOf(db, quiz), s, await db.sheetPhoto(widget.sheetId), await db.nameCrop(widget.sheetId), s == null ? null : await db.getClassList(s.row.classListId), pass);
      },
      builder: (context, (QuizKeys, SheetView?, Uint8List?, Uint8List?, ClassList?, int) data) {
        final (keys, s, photo, crop, list, pass) = data;
        final quiz = keys.quiz;
        // Deleted or replaced by a re-scan.
        if (s == null) return const TitledPage(title: 'Sheet', body: EmptyNote('This sheet is gone.'));
        final p = context.palette;
        final grade = s.grade;
        final template = templateOf(quiz);
        final byId = {for (final q in grade?.questions ?? <QuestionScore>[]) q.questionId: q};
        final scored = [for (final q in template.questions) if (byId[q.id] case final r? when r.maxPoints > 0) (q, r)];
        final right = scored.where((e) => !e.$2.needsReview && e.$2.points >= e.$2.maxPoints).length;
        final partly = scored.where((e) => !e.$2.needsReview && _partly(e.$2)).length;
        final wrong = scored.where((e) => !e.$2.needsReview && e.$2.points <= 0).length;
        final student = s.student;
        return Scaffold(
          appBar: AppBar(actions: [
            if (student != null) _summaryButton(context, student),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: ListView(children: [
                  Eyebrow('${s.typed ? 'Typed sheet' : 'Scanned sheet'} · ${quiz.name}', padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 4, gutter, 0),
                    child: Text(lastFirst(s.name), style: pageTitle(p.ink)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                    child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text(s.studentId.isEmpty ? 'No Student ID' : s.studentId, style: sheetText(14, color: p.muted)),
                      if (s.set case final set?) StatusPill('Set $set', strong: true),
                      if (list != null)
                        Container(
                          constraints: const BoxConstraints(minHeight: 30),
                          padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
                          decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, spacing: 7, children: [
                            ClassDot(list),
                            Flexible(child: Text(list.name, style: sheetText(14, weight: FontWeight.w700, color: p.ink))),
                          ]),
                        ),
                    ]),
                  ),
                  s.typed ? _typedCard(context, quiz, s, pass) : _photoCard(context, s, photo),
                  if (crop != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
                      child: Semantics(
                        label: 'Handwritten name',
                        image: true,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: _paper(context, Image.memory(crop, width: double.infinity, fit: BoxFit.fitWidth, filterQuality: FilterQuality.medium)),
                        ),
                      ),
                    ),
                  if (grade != null && s.typedScore == null) _strip(context, right, wrong, s.toCheck, s.percent == null ? null : s.percent! >= pass ? Status.passed : Status.below),
                  if (partly > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
                      child: Text('$partly partly right.${s.score == null ? '' : ' ${fmtNum(s.score!)} of ${fmtNum(grade!.maxScore)} points.'}',
                          style: sheetText(14, color: p.muted)),
                    ),
                  if (student == null) _unmatched(context, s),
                  for (final f in s.openFlags)
                    if (template.questions.where((q) => q.id == f.questionId).firstOrNull case final q?) _note(context, s, f, q),
                  if (grade != null && s.typedScore == null) _answers(context, keys.jsonOf(s.row.setLetter), scored, {for (final f in s.openFlags) f.questionId: f}),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: p.red, textStyle: sheetText(15, weight: FontWeight.w700)),
                        icon: BoardIcons.trash(size: 18, color: p.red),
                        label: Text(s.typed ? 'Delete' : 'Remove this sheet'),
                        onPressed: () => s.typed ? _deleteTyped(s) : _remove(s),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ]),
              ),
              if (s.openFlags.isNotEmpty)
              Container(
                decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.hairline))),
                padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 26),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                  Text('Saving updates ${lastFirst(s.name)}\'s score and student summary', style: sheetText(12, weight: FontWeight.w500, color: p.muted)),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), textStyle: sheetText(16, weight: FontWeight.w700)),
                    onPressed: _held.isEmpty ? () => Navigator.pop(context) : () => _save(s), // nothing held: nothing to write
                    child: const Text('Save and re-score'),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  /// To every quiz of this student.
  Widget _summaryButton(BuildContext context, Student student) {
    final say = 'All quizzes of ${lastFirst(student.name)}';
    void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentReportScreen(studentRowId: student.id)));
    return Tooltip(
      message: say,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: say,
        onTap: open,
        excludeSemantics: true,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), textStyle: sheetText(15, weight: FontWeight.w700)),
          icon: BoardIcons.person(size: 18),
          label: const Text('Summary'),
          onPressed: open,
        ),
      ),
    );
  }

  /// A typed result's card, where a scan has its photo: when, why, the typed score, and how to change it.
  Widget _typedCard(BuildContext context, Quiz quiz, SheetView s, int pass) {
    final p = context.palette;
    final student = s.student!, score = s.typedScore;
    final reason = typedReasons[s.typedReason];
    final result = s.percent == null ? null : (s.percent! >= pass ? Status.passed : Status.below);
    void change() => score == null
        ? Navigator.push(context, MaterialPageRoute(builder: (_) => TypeAnswersScreen(quiz: quiz, student: student, sheetId: s.row.id, initial: s.responses, initialReason: s.typedReason, set: s.set)))
        : showTypeScoreSheet(context, ref.read(dbProvider), quiz: quiz, student: student, sheet: s.row);
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        Align(alignment: Alignment.centerLeft, child: TypedTag(reason: reason)),
        Text('No photo: typed by the teacher', style: sheetText(15, weight: FontWeight.w700)),
        Text('Typed ${scannedLabel(s.row.createdAt)}', style: sheetText(12, color: p.muted)),
        if (score != null)
          MergeSemantics(
            child: Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (s.typedOverTotal)
                Text('Typed score is above the new total', style: sheetText(15, weight: FontWeight.w800, color: p.red))
              else ...[
                Text.rich(
                  TextSpan(text: fmtNum(score), children: [TextSpan(text: '/${fmtNum(s.grade?.maxScore ?? 0)}', style: sheetText(15, weight: FontWeight.w700, color: p.muted))]),
                  style: sheetText(28, weight: FontWeight.w800, tabular: true, color: p.ink),
                ),
                if (result != null) StatusChip(result),
              ],
            ]),
          ),
        const SizedBox(height: 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), textStyle: sheetText(14, weight: FontWeight.w700)),
          onPressed: change,
          child: Text(score == null ? 'Edit answers' : 'Change score'),
        ),
      ]),
    );
  }

  Widget _photoCard(BuildContext context, SheetView s, Uint8List? photo) {
    final p = context.palette;
    final when = 'Scanned ${scannedLabel(s.row.createdAt)}';
    void view() => Navigator.push(context, MaterialPageRoute(builder: (_) => ZoomScreen(
            title: lastFirst(s.name),
            image: Image.memory(photo!, semanticLabel: 'Photo of the sheet', errorBuilder: _noPhoto),
          )));
    ButtonStyle pill() => OutlinedButton.styleFrom(
          minimumSize: const Size(48, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: sheetText(14, weight: FontWeight.w700),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(14)),
      child: Row(spacing: 14, children: [
        if (photo != null)
        Tooltip(
          message: 'View the photo of this sheet',
          child: InkWell(
            onTap: view,
            child: Transform.rotate(
              angle: -2 * 3.14159265 / 180,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                // gaplessPlayback: a reload hands over new bytes of the same photo; it must not blink
                child: Image.memory(photo, width: 84, height: 104, fit: BoxFit.cover, cacheHeight: 312, gaplessPlayback: true, errorBuilder: _noPhoto),
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(photo == null ? 'No photo of this sheet' : 'Photo of the sheet', style: sheetText(15, weight: FontWeight.w700)),
            Text(when, style: sheetText(12, color: p.muted)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (photo != null) OutlinedButton.icon(style: pill(), icon: BoardIcons.image(size: 16), label: const Text('View'), onPressed: view),
              if (ScanScreen.open == 0)
                OutlinedButton.icon(
                  style: pill(),
                  icon: BoardIcons.scan(size: 16),
                  label: const Text('Rescan'),
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    final db = ref.read(dbProvider);
                    await nav.push(MaterialPageRoute(builder: (_) => ScanScreen(quizId: widget.quizId, classListId: s.row.classListId)));
                    // A rescan replaces this sheet: there is nothing left to show here.
                    if (mounted && !(await db.sheetsFor(widget.quizId)).any((x) => x.id == widget.sheetId)) nav.pop();
                  },
                ),
            ]),
          ]),
        ),
      ]),
    );
  }

  /// Some of the points, not all: a select-all scored by its letters.
  static bool _partly(QuestionScore r) => r.points > 0 && r.points < r.maxPoints;

  /// Right, wrong, and what is left to check; once nothing is, the [result].
  Widget _strip(BuildContext context, int right, int wrong, int toCheck, Status? result) {
    final p = context.palette;
    Widget cell(String label, int n, {Color? color, bool first = false, Widget? value}) => Expanded(
          child: MergeSemantics(
            child: Container(
              padding: EdgeInsets.fromLTRB(first ? 0 : 12, 10, 0, 10),
              decoration: first ? null : BoxDecoration(border: Border(left: BorderSide(color: p.hairline))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: sheetText(12, color: p.muted)),
                value ?? Text('$n', style: sheetText(24, weight: FontWeight.w800, color: color ?? p.ink)),
              ]),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: Row(children: [
        cell('Right', right, first: true),
        cell('Wrong', wrong, color: p.red),
        toCheck == 0 && result != null
            ? cell('Result', 0, value: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: StatusChip(result)))
            : cell('To check', toCheck),
      ]),
    );
  }

  /// The flagged question's close-up, so it can be fixed here without the paper or the whole photo (owner, 2026-12-09).
  Widget _closeUp(BuildContext context, SheetView s, Flag f) => switch (s.crops[f.questionId]) {
        final png? => Semantics(
            image: true,
            label: 'Close-up of the marks',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              // white on purpose: the photo is of a real paper sheet
              child: ColoredBox(
                color: Colors.white,
                child: Image.memory(png, height: 96, fit: BoxFit.contain, filterQuality: FilterQuality.medium, excludeFromSemantics: true),
              ),
            ),
          ),
        _ => const SizedBox.shrink(),
      };

  Widget _noteShell(BuildContext context, {required String heading, required String help, required Widget body}) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: p.note,
        border: Border(left: BorderSide(color: p.needsYou, width: 4)),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(14)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(spacing: 6, children: [
          BoardIcons.flag(size: 16, color: p.ink),
          Expanded(child: Text(heading, style: sheetText(13, weight: FontWeight.w800, color: p.ink))),
        ]),
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(help, style: sheetText(14, color: p.muted))),
        Padding(padding: const EdgeInsets.only(top: 12), child: body),
      ]),
    );
  }

  Widget _unmatched(BuildContext context, SheetView s) => _noteShell(
        context,
        heading: 'This sheet is not matched to a student',
        help: 'Choose who it belongs to.',
        body: OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), backgroundColor: context.palette.paper),
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => CheckScreen(quizId: widget.quizId, classListId: s.row.classListId, onlySheetId: widget.sheetId))),
          child: const Text('Choose student'),
        ),
      );

  /// A choice question is fixed here; other kinds (a number, a ranking, text) go to the check screen.
  Widget _note(BuildContext context, SheetView s, Flag f, Question q) {
    final p = context.palette;
    final multi = q.answerType == 'multi_select';
    final choice = multi || const {'options', 'true_false', 'ordinal_scale'}.contains(q.answerType);
    final marks = flagMarks(f, q);
    final what = f.reason == 'multiple' && marks.length == 2 ? 'two bubbles filled (${marks[0]} and ${marks[1]})' : flagWhat(f, q);
    final heading = 'Question ${q.label}: $what';
    if (!choice) {
      return _noteShell(
        context,
        heading: heading,
        help: 'Look at the close-up, then pick what the student meant.',
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          _closeUp(context, s, f),
          OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), backgroundColor: p.paper),
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => CheckScreen(quizId: widget.quizId, classListId: s.row.classListId, onlySheetId: widget.sheetId))),
          child: const Text('Fix'),
          ),
        ]),
      );
    }
    // a select-all's clear letters come with the first tap on an unclear one, as on the Check screen
    final clear = [if (multi && f.suggestion is List) for (final l in f.suggestion as List) '$l'];
    final read = {...flagMarks(f, q), ...clear};
    final held = _held[q.id];
    final blank = _held.containsKey(q.id) && held == null;
    bool picked(String l) => held is List ? held.contains(l) : held == l;
    void tap(String l) => setState(() {
          if (multi) {
            final list = [if (_held.containsKey(q.id)) ...?(held as List?) else for (final x in clear) if (x != l) x];
            list.contains(l) ? list.remove(l) : list.add(l);
            if (list.isEmpty) {
              _held.remove(q.id); // nothing picked is not an answer
            } else {
              _held[q.id] = list..sort();
            }
          } else {
            _held[q.id] = l;
          }
        });
    return _noteShell(
      context,
      heading: heading,
      help: 'Look at the close-up, then pick what the student meant.',
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
        _closeUp(context, s, f),
        Row(spacing: 8, children: [
          for (final l in q.colLabels)
            Expanded(
              child: Semantics(
                button: true,
                selected: picked(l),
                label: l,
                excludeSemantics: true,
                onTap: () => tap(l),
                child: GestureDetector(
                  onTap: () => tap(l),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: picked(l) ? p.ink : p.paper,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: read.contains(l) || picked(l) ? p.ink : p.outline, width: read.contains(l) || picked(l) ? 2 : 1),
                    ),
                    child: Text(l, style: sheetText(17, weight: FontWeight.w800, color: picked(l) ? p.paper : p.ink)),
                  ),
                ),
              ),
            ),
        ]),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            textStyle: sheetText(15, weight: FontWeight.w700),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            backgroundColor: blank ? p.ink : p.paper,
            foregroundColor: blank ? p.paper : p.ink,
          ),
          onPressed: () => setState(() => _held[q.id] = null),
          child: Text(blank ? 'Left blank (no point)' : 'Leave blank (no point)'),
        ),
      ]),
    );
  }

  Widget _answers(BuildContext context, String? keyJson, List<(Question, QuestionScore)> scored, Map<String, Flag> open) {
    final p = context.palette;
    Widget row(Question q, QuestionScore r) {
      final resp = r.response;
      // A check shows the marks the engine saw ("B+C"), not its guess.
      final flag = open[q.id];
      final given = flag != null ? flagMarks(flag, q).join('+') : resp is List ? resp.join('+') : '${resp ?? ''}';
      final ok = r.points >= r.maxPoints, partly = _partly(r);
      final tone = partly ? p.ink : p.red;
      final scale = MediaQuery.textScalerOf(context);
      final side = scale.scale(26);
      // A pill that is round for one letter and grows for "A+B+C" or a number, never cut off.
      final Widget mark = Container(
        constraints: BoxConstraints(minWidth: side, minHeight: side),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: r.needsReview ? p.needsYou : ok ? p.ink : null,
          borderRadius: BorderRadius.circular(side / 2),
          border: r.needsReview || ok ? null : Border.all(color: tone, width: 2),
        ),
        child: Text(given.isEmpty ? (r.needsReview ? '?' : '–') : given,
            maxLines: 1, softWrap: false, style: sheetText(13, weight: FontWeight.w800, color: r.needsReview ? p.onNeedsYou : ok ? p.paper : tone)),
      );
      return Semantics(
        container: true,
        label: 'Question ${q.label}: ${r.needsReview ? 'to check' : ok ? 'right' : partly ? 'partly right, ${fmtNum(r.points)} of ${r.maxPoints == 1 ? '1 point' : '${fmtNum(r.maxPoints)} points'}' : 'wrong'}',
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
          child: ExcludeSemantics(
            child: Row(spacing: 10, children: [
              SizedBox(
                width: scale.scale(scored.length > 99 ? 30 : 22),
                child: Text(q.label, softWrap: false, textAlign: TextAlign.right, style: sheetText(14, weight: FontWeight.w800, color: p.muted)),
              ),
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: mark)),
              if (r.needsReview)
                Text('check', style: sheetText(12, weight: FontWeight.w800, color: p.ink))
              else if (ok)
                BoardIcons.check(size: 15, color: p.ink, stroke: 2.4)
              else
                Flexible(
                  child: Text('${partly ? '${fmtNum(r.points)} of ${fmtNum(r.maxPoints)}\n' : ''}key ${keyAnswer(keyJson, r.questionId)}',
                      maxLines: partly ? 2 : 1, overflow: TextOverflow.ellipsis, style: sheetText(12, weight: FontWeight.w700, color: tone)),
                ),
            ]),
          ),
        ),
      );
    }

    final half = (scored.length + 1) ~/ 2;
    List<Widget> column(Iterable<(Question, QuestionScore)> rows) => [for (final (q, r) in rows) row(q, r)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(gutter, 22, gutter, 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('All answers', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
          Row(spacing: 10, children: [
            Row(spacing: 4, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle)),
              Text('right', style: sheetText(12, color: p.muted)),
            ]),
            Row(spacing: 4, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.red, width: 2))),
              Text('wrong', style: sheetText(12, color: p.muted)),
            ]),
          ]),
        ]),
      ),
      Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
        padding: const EdgeInsets.symmetric(horizontal: gutter),
        // Two columns of the board; one when large text leaves a column too narrow for "key B".
        child: largeText(context)
            ? Column(children: column(scored))
            : Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 18, children: [
                Expanded(child: Column(children: column(scored.take(half)))),
                Expanded(child: Column(children: column(scored.skip(half)))),
              ]),
      ),
    ]);
  }

  /// A photo of white paper glares on the dark page: there it is inverted, light handwriting on dark.
  Widget _paper(BuildContext context, Widget photo) => Theme.of(context).brightness == Brightness.light
      ? photo
      : ColorFiltered(
          colorFilter: const ColorFilter.matrix([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0]),
          child: photo,
        );

  /// A photo that cannot be decoded shows nothing, like a sheet without one.
  static Widget _noPhoto(BuildContext _, Object _, StackTrace? _) => const SizedBox.shrink();
}
