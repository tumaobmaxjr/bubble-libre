import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/delete_quiz_sheet.dart';
import '../widgets/page.dart';
import '../widgets/quiz_form.dart';
import 'key_screen.dart';
import 'quiz_screen.dart';

const _recordOnly = {'code', 'matrix', 'ordinal_scale'}; // no answer to set

typedef _Loaded = ({Quiz quiz, List<SheetRow> sheets, List<(ClassList, int)> lists, List<int> assigned});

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
  late int _startDigits;
  var _busy = false;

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
    _startDigits = values.digits;
    return values;
  }

  Future<bool> _ask(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep the questions')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  static String _printedNote(Quiz q) =>
      'Sheets were printed with ${questionCount(templateOf(q))} rows. A different number means printing new sheets and scanning again.';

  /// Pops true once saved. Stays on the form if the write fails, with nothing half written.
  Future<void> _save(QuizFormValues v) async {
    if (_busy) return; // a second tap must not save or ask twice
    _busy = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final db = ref.read(dbProvider);
      final quiz = (await db.getQuiz(widget.quizId))!; // the key may have been set since this screen opened
      final scanned = (await db.sheetsFor(quiz.id)).isNotEmpty;
      final locked = AppDb.isLocked(quiz, scanned: scanned);
      final newQuestions = !sameSections(v.sections, _startSections);
      final changed = newQuestions || v.digits != _startDigits;
      if (!mounted) return;
      if (changed && locked) {
        if (await _ask('Print new sheets?', _printedNote(quiz), 'Make a new copy')) await _saveCopy(v);
        return;
      }
      if (newQuestions &&
          quiz.keyJson != null &&
          !await _ask('Change the questions?', 'This clears the answer key, because the questions no longer match it.',
              'Change and clear key')) {
        return;
      }
      await db.transaction(() async {
        if (changed) {
          await updateQuizSpec(db, quiz.id, v.spec);
          // Only the ID columns moved: the same questions, so the key still fits them.
          if (!newQuestions && quiz.keyJson != null) await db.setKey(quiz.id, quiz.keyJson!);
        } else if (v.trimmedName != quiz.name) {
          await db.renameQuiz(quiz.id, v.trimmedName);
        }
        await _writeOther(db, quiz.id, v);
      });
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
    } finally {
      _busy = false;
    }
  }

  /// The sheets out there stay readable: the original is left as it is, and a new layout gets a new id.
  Future<void> _saveCopy(QuizFormValues v) async {
    final db = ref.read(dbProvider);
    final copy = await db.transaction(() async {
      final name = '${v.trimmedName} (copy)';
      final id = await db.duplicateQuiz(widget.quizId, name: name);
      await updateQuizSpec(db, id, {...v.spec, 'name': name});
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

  Widget _keyRow(Quiz quiz, Template t) {
    final questions = t.questions.where((q) => !_recordOnly.contains(q.answerType));
    final set = questions.where((q) => keyAnswer(quiz.keyJson, q.id).isNotEmpty).length;
    return BoxRow(
      title: '$set of ${questions.length} answers set',
      subtitle: 'Change letters or scan a new key sheet',
      action: 'Edit key',
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyScreen(quizId: quiz.id))),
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
          lists: [for (final c in await db.allClassLists()) (c, students.where((s) => s.classListId == c.id).length)],
          assigned: await db.classesOf(quiz.id),
        );
      },
      builder: (context, d) {
        if (d == null) return const Scaffold();
        final v = _values ??= _start(d);
        final n = d.sheets.length;
        final locked = AppDb.isLocked(d.quiz, scanned: n > 0);
        return ListenableBuilder(
          listenable: v,
          builder: (context, _) {
            final changed = !sameSections(v.sections, _startSections) || v.digits != _startDigits;
            final ready = v.trimmedName.isNotEmpty && (!changed || v.error == null);
            final p = context.palette;
            return FormPage(
              closeLabel: 'Close without saving',
              note: 'Nothing changes until you save',
              eyebrow: 'Edit quiz',
              title: d.quiz.name,
              summary: changed && v.error != null
                  ? FormError(v.error!)
                  : n == 0
                      ? null
                      : Text(n == 1 ? 'Saving re-scores 1 sheet and refreshes its student summary' : 'Saving re-scores $n sheets and refreshes their student summaries',
                          style: sheetText(13, weight: FontWeight.w500, color: p.muted)),
              secondary: 'Cancel',
              onSecondary: () => Navigator.pop(context),
              primary: 'Save changes',
              onPrimary: ready ? () => _save(v) : null,
              children: [
                if (n > 0)
                  NoteBox(
                    n == 1
                        ? '1 sheet is already scanned. Changing the pass mark or the key re-scores it and refreshes its student summary.'
                        : '$n sheets are already scanned. Changing the pass mark or the key re-scores them and refreshes their student summaries.',
                    size: 13,
                    margin: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
                  ),
                QuizForm(
                  values: v,
                  heading: 'Edit quiz · ${d.quiz.name}',
                  editing: true,
                  countNote: locked ? _printedNote(d.quiz) : null,
                  countError: changed ? v.error : null,
                  digitsLocked: locked,
                  answerKey: _keyRow(d.quiz, templateOf(d.quiz)),
                  classes: [
                    for (final (c, _) in d.lists)
                      () {
                        final sheets = d.sheets.where((s) => s.classListId == c.id).length;
                        return ClassChoice(
                          list: c,
                          detail: sheets > 0 ? '${plural(sheets, 'sheet')} scanned' : 'Not scanned yet',
                          locked: sheets > 0,
                          shownFirst: d.assigned.contains(c.id),
                        );
                      }(),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 30, gutter, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Divider(height: 1, thickness: 1, color: p.hairline),
                    const SizedBox(height: 20),
                    const FieldLabel('Danger zone'),
                    DangerButton('Delete this quiz', onPressed: () => showDeleteQuizSheet(context, widget.quizId)),
                  ]),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
