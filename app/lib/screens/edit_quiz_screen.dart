import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/delete_quiz_sheet.dart';
import '../widgets/board_icons.dart';
import '../widgets/page.dart';
import '../widgets/item_scoring_sheet.dart' show pointsText;
import '../widgets/quiz_form.dart';
import '../widgets/leave_guard.dart';
import '../widgets/save_changes_sheet.dart';
import 'key_screen.dart';
import 'quiz_screen.dart';

const _recordOnly = {'code', 'matrix', 'ordinal_scale'}; // no answer to set

// each class with the digits of its longest ID
typedef _Loaded = ({Quiz quiz, List<SheetRow> sheets, List<(ClassList, int)> lists, List<int> assigned, Quiz? original, QuizKeys keys});

/// Changes a quiz. Nothing is written until Save changes, which pops true.
class EditQuizScreen extends ConsumerStatefulWidget {
  const EditQuizScreen({super.key, required this.quizId});

  final int quizId;

  @override
  ConsumerState<EditQuizScreen> createState() => _EditQuizScreenState();
}

class _EditQuizScreenState extends ConsumerState<EditQuizScreen> {
  QuizFormValues? _values;
  late List<Map<String, dynamic>> _startSections;
  late int _startDigits, _startPerPage, _startSets;
  late String _startPaper;
  late String _startNote, _opened; // [_filled] as it opened
  late Set<int> _startClasses;
  String? _rule; // which retake score counts; kept on the original, so a retake quiz only shows it
  var _busy = false;
  var _revealed = false; // Save was tapped with something wrong

  @override
  void dispose() {
    _values?.dispose();
    super.dispose();
  }

  QuizFormValues _start(_Loaded d) {
    final spec = specOf(d.quiz)!;
    _startSections = (spec['sections'] as List).map((s) => (s as Map).cast<String, dynamic>()).toList();
    final values = QuizFormValues(
      name: d.quiz.name,
      base: {...spec}..remove('name')..remove('sections'),
      sections: _startSections,
      passPercent: d.quiz.passPercent,
      classIds: d.assigned.toSet(),
      date: d.quiz.quizDate,
    );
    values.sets = _startSets = d.keys.letters.length;
    values.fewestSets = [for (final s in d.sheets) AppDb.setLetters.indexOf(s.setLetter ?? 'A') + 1].fold(1, max);
    _startDigits = values.digits;
    _startPerPage = values.perPage;
    _startPaper = values.paper;
    _startNote = values.instructions.text.trim();
    _startClasses = {...d.assigned};
    _rule = d.quiz.retakeRule;
    _opened = _filled(values);
    return values;
  }

  String _filled(QuizFormValues v) => '${v.filled}$_rule';

  static double _pointsOf(Map<String, dynamic> section) => (section['points'] as num?)?.toDouble() ?? 1;

  static const _printedNote = 'Changing this means printing new sheets.';

  /// Pops true once saved. Stays on the form if the write fails, with nothing half written.
  Future<void> _save(QuizFormValues v) async {
    if (_busy) return; // a second tap must not save or ask twice
    _busy = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final db = ref.read(dbProvider);
      final quiz = (await db.getQuiz(widget.quizId))!; // the key may have been set since this screen opened
      final n = (await db.sheetsFor(quiz.id)).length;
      final locked = AppDb.isLocked(quiz, scanned: n > 0);
      final newQuestions = !sameLayout(v.sections, _startSections);
      final scoring = !newQuestions && !sameSections(v.sections, _startSections); // points or how to score only: a re-score
      final changed = newQuestions || v.digits != _startDigits || v.perPage != _startPerPage || v.paper != _startPaper;
      final copy = changed && locked;
      final keys = await keysOf(db, quiz);
      final gone = [for (final l in keys.letters.skip(v.sets)) l];
      final lists = await db.allClassLists();
      if (!mounted) return;
      String names(Set<int> ids) {
        final n = [for (final c in lists) if (ids.contains(c.id)) c.name];
        return n.isEmpty ? 'none' : n.join(', ');
      }
      final rows = <ChangeRow>[
        if ((n > 0 || copy) && v.passPercent != quiz.passPercent)
          (
            title: 'Pass mark ${quiz.passPercent}% → ${v.passPercent}%',
            note: copy
                ? 'Applies to the new copy; the original keeps ${quiz.passPercent}%.'
                : n == 1 ? 'Re-scores the sheet and refreshes its student summary.' : 'Re-scores the $n sheets and refreshes their student summaries.',
            warn: false,
            icon: BoardIcons.bars,
          ),
        if (scoring && n > 0)
          (
            title: _startSections.length == 1 && sameSections([{...v.sections.single}..remove('points')], [{..._startSections.single}..remove('points')])
                ? 'Points each ${pointsText(_pointsOf(_startSections.single))} → ${pointsText(_pointsOf(v.sections.single))}'
                : 'Points and scoring',
            note: n == 1 ? 'Re-scores the sheet and refreshes its student summary.' : 'Re-scores the $n sheets and refreshes their student summaries.',
            warn: false,
            icon: BoardIcons.bars,
          ),
        if (newQuestions && (copy || !keys.none))
          (
            title: _startSections.length == 1 &&
                    v.sections.length == 1 &&
                    questionsIn(_startSections.single) == questionsIn(v.sections.single)
                ? 'Choices ${sectionLabel(_startSections.single)} → ${sectionLabel(v.sections.single)}'
                : 'Questions ${sectionsLine(_startSections)} → ${sectionsLine(v.sections)}',
            note: copy ? 'Printed sheets won\'t match. This saves as a new copy.' : 'This clears the answer key, because the questions no longer match it.',
            warn: true,
            icon: BoardIcons.warning,
          ),
        if (locked && v.digits != _startDigits)
          (
            title: 'Student ID digits $_startDigits → ${v.digits}',
            note: 'Printed sheets won\'t match. This saves as a new copy.',
            warn: true,
            icon: BoardIcons.warning,
          ),
        if (v.paper != _startPaper) // locked here only when a key sheet was printed with this page open
          (
            title: 'Paper ${paperName({'paper': _startPaper})} → ${paperName(v.base)}',
            note: locked ? 'Printed sheets won\'t match. This saves as a new copy.' : 'The sheet is laid out again.',
            warn: locked,
            icon: locked ? BoardIcons.warning : BoardIcons.list,
          ),
        if (v.perPage != _startPerPage)
          (
            title: 'Sheets per page $_startPerPage → ${v.perPage}',
            note: locked ? 'Printed sheets won\'t match. This saves as a new copy.' : 'The sheet is laid out again.',
            warn: locked,
            icon: locked ? BoardIcons.warning : BoardIcons.list,
          ),
        // sets come and go without a new copy: what was printed is Set A, and a set with sheets stays
        if (!copy && v.sets > _startSets && locked)
          (
            title: 'Sets $_startSets → ${v.sets}',
            note: '${_startSets == 1 ? 'The sheets already printed are Set A. ' : ''}Print the new sets before the quiz.',
            warn: false,
            icon: BoardIcons.list,
          ),
        if (!copy && gone.isNotEmpty && (locked || gone.any((l) => keys.jsonOf(l) != null)))
          (
            title: 'Remove ${joinNames([for (final l in gone) 'Set $l'])}',
            note: '${gone.length == 1 ? 'Its answer key goes' : 'Their answer keys go'} too.${locked ? ' ${gone.length == 1 ? 'Its' : 'Their'} printed sheets can no longer be scanned.' : ''}',
            warn: true,
            icon: BoardIcons.warning,
          ),
        if (v.classIds.length != _startClasses.length || !v.classIds.containsAll(_startClasses))
          (
            title: 'Classes: ${names(_startClasses)} → ${names(v.classIds)}',
            note: v.classIds.any((c) => !_startClasses.contains(c))
                ? 'Scanning for a new class can start right away.'
                : 'Classes taken off no longer have this quiz.',
            warn: false,
            icon: BoardIcons.list,
          ),
      ];
      if (rows.isNotEmpty &&
          !await showSaveChangesSheet(context,
              quizName: quiz.name,
              sheets: n,
              rows: rows,
              action: copy ? 'Save as a new copy' : n > 0 ? 'Save and re-score' : 'Save changes')) {
        return;
      }
      if (copy) {
        if (quiz.retakeOf == null) await _writeRule(db, quiz.id); // the original keeps the rule change; the copy starts without one
        await _saveCopy(v, keepKeys: !newQuestions);
        return;
      }
      await db.transaction(() async {
        if (changed) {
          await (newQuestions ? updateQuizSpec(db, quiz.id, v.spec) : updateQuizSpecKeepingKeys(db, quiz.id, v.spec));
        } else {
          if (scoring) await db.setSections(quiz.id, v.sections);
          if (v.trimmedName != quiz.name || v.instructions.text.trim() != _startNote) {
            await db.renameQuiz(quiz.id, v.trimmedName, instructions: v.instructions.text.trim()); // a note is not layout
          }
        }
        await db.setSetCount(quiz.id, v.sets);
        await _writeOther(db, quiz.id, v);
        if (quiz.retakeOf == null) await _writeRule(db, quiz.id);
      });
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
    } finally {
      _busy = false;
    }
  }

  /// The sheets out there stay readable: the original is left as it is, and a new layout gets a new id.
  Future<void> _saveCopy(QuizFormValues v, {required bool keepKeys}) async {
    final db = ref.read(dbProvider);
    final copy = await db.transaction(() async {
      final name = '${v.trimmedName} (copy)';
      final id = await db.duplicateQuiz(widget.quizId, name: name);
      final spec = {...v.spec, 'name': name};
      await (keepKeys ? updateQuizSpecKeepingKeys(db, id, spec) : updateQuizSpec(db, id, spec));
      await db.setSetCount(id, v.sets);
      await _writeOther(db, id, v);
      return id;
    });
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => QuizScreen(quizId: copy)));
  }

  static Future<void> _writeOther(AppDb db, int id, QuizFormValues v) async {
    await db.setPassPercent(id, v.passPercent);
    await db.setQuizClasses(id, v.classIds.toList());
    if (v.date case final date?) await db.setQuizDate(id, date);
  }

  /// Written with the rest on Save changes; re-scores nothing, it only picks a different try. A copy starts without one.
  Future<void> _writeRule(AppDb db, int id) async {
    if (_rule != (await db.getQuiz(id))?.retakeRule) await db.setRetakeRule(id, _rule);
  }

  Widget _keyRow(QuizKeys keys, Template t) {
    final quiz = keys.quiz;
    final questions = t.questions.where((q) => !_recordOnly.contains(q.answerType));
    final set = questions.where((q) => keyAnswer(quiz.keyJson, q.id).isNotEmpty).length;
    return BoxRow(
      title: 'Answer key',
      subtitle: keys.sets.isEmpty ? '$set of ${questions.length} set' : setKeysLine(keys),
      action: 'Edit key',
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: quiz.id))),
    );
  }

  /// "If a student retakes, which score counts?" Read-only on a retake quiz, which follows its original.
  Widget _ruleField(_Loaded d) {
    final p = context.palette;
    const label = FieldLabel('If a student retakes, which score counts?');
    String? name(String? r) => switch (r) { 'highest' => 'Highest', 'latest' => 'Latest', _ => null };
    if (d.quiz.retakeOf != null) {
      final from = d.original;
      final set = name(from?.retakeRule);
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          label,
          Row(children: [
            Expanded(
              child: Text.rich(TextSpan(style: sheetText(15, color: p.ink), children: [
                if (set != null) ...[
                  TextSpan(text: set, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
                  if (from != null) TextSpan(text: ', set on ${from.name}', style: sheetText(15, color: p.muted)),
                ] else
                  TextSpan(text: 'Not chosen yet${from == null ? '' : ' on ${from.name}'}. The app asks at the first retake.'),
              ])),
            ),
            if (from != null)
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: p.ink, textStyle: sheetText(14, weight: FontWeight.w700)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditQuizScreen(quizId: from.id))),
                child: Text('Open ${from.name}', style: const TextStyle(decoration: TextDecoration.underline)),
              ),
          ]),
        ]),
      );
    }
    final help = switch (_rule) {
      'highest' => 'Their best try counts. Changing this re-scores nothing: it only picks a different try.',
      'latest' => 'Their newest try counts. Changing this re-scores nothing: it only picks a different try.',
      _ => 'Not chosen yet. The app asks at the first retake.',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        label,
        PillChoice<String?>(
          options: const [('highest', 'Highest'), ('latest', 'Latest')],
          current: _rule,
          onPick: (r) => setState(() => _rule = r),
        ),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(help, style: sheetText(12, color: p.muted).copyWith(height: 1.4))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Live<_Loaded?>(
      load: (db) async {
        final quiz = await db.getQuiz(widget.quizId);
        if (quiz == null) return null;
        final students = await db.allStudents();
        return (
          quiz: quiz,
          sheets: await db.sheetsFor(quiz.id),
          lists: [for (final c in await db.allClassLists()) (c, longestId(students, c.id))],
          assigned: await db.classesOf(quiz.id),
          original: quiz.retakeOf == null ? null : await db.getQuiz(quiz.retakeOf!),
          keys: await keysOf(db, quiz),
        );
      },
      builder: (context, d) {
        if (d == null) return const Scaffold();
        final v = _values ??= _start(d);
        final n = d.sheets.length;
        final locked = AppDb.isLocked(d.quiz, scanned: n > 0);
        return LeaveGuard(
          changed: () => !_busy && _filled(v) != _opened,
          lost: 'Your changes will be lost.',
          child: ListenableBuilder(
          listenable: v,
          builder: (context, _) {
            final changed = !sameLayout(v.sections, _startSections) || v.digits != _startDigits || v.perPage != _startPerPage || v.paper != _startPaper;
            final classes = [
              for (final (c, longest) in d.lists)
                () {
                  final sheets = d.sheets.where((s) => s.classListId == c.id).length;
                  return ClassChoice(
                    list: c,
                    detail: sheets > 0 ? '${plural(sheets, 'sheet')} scanned' : 'Not scanned',
                    longestId: longest,
                    onQuiz: sheets > 0 || _startClasses.contains(c.id),
                    locked: sheets > 0,
                  );
                }(),
            ];
            // a save that makes a new copy locks nothing: its unprinted sheet must hold every ticked class's IDs
            final keepsPrint = locked && !changed;
            final ids = idProblem(v, classes, locked: keepsPrint);
            final p = context.palette;
            return FormPage(
              closeLabel: 'Close without saving',
              centered: true,
              title: 'Edit quiz',
              summary: n == 0
                  ? null
                  : Text(n == 1 ? 'Saving re-scores 1 sheet and refreshes its student summary' : 'Saving re-scores $n sheets and refreshes their student summaries',
                      style: sheetText(13, weight: FontWeight.w500, color: p.muted)),
              secondary: 'Cancel',
              onSecondary: () => Navigator.maybePop(context),
              primary: 'Save changes',
              onPrimary: v.noteChecking ? null : () => _save(v), // busy: the note is not checked yet
              problems: v.problems(count: changed ? v.error : null, classes: ids?.blocks ?? false),
              revealed: _revealed,
              onReveal: () => setState(() => _revealed = true),
              secondarySaves: false,
              children: [
                if (n > 0)
                  NoteBox(
                    n == 1
                        ? '1 sheet is already scanned. Changing the pass mark or the key re-scores it.'
                        : '$n sheets are already scanned. Changing the pass mark or the key re-scores them.',
                    size: 13,
                    margin: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
                  ),
                QuizForm(
                  values: v,
                  templateId: d.quiz.id,
                  editing: true,
                  countNote: locked ? _printedNote : null,
                  countError: changed ? v.error : null,
                  revealed: _revealed,
                  digitsLocked: locked,
                  keepsPrint: keepsPrint,
                  perPageLocked: locked,
                  answerKey: _keyRow(d.keys, templateOf(d.quiz)),
                  moreExtra: _ruleField(d),
                  classes: classes,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: p.red,
                      minimumSize: const Size.fromHeight(44),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      textStyle: sheetText(15, weight: FontWeight.w700),
                    ),
                    icon: BoardIcons.trash(size: 17, color: p.red),
                    label: const Text('Delete this quiz'),
                    onPressed: () => showDeleteQuizSheet(context, widget.quizId),
                  ),
                ),
              ],
            );
          },
          ),
        );
      },
    );
  }
}
