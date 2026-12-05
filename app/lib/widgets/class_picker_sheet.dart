import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../screens/new_class_screen.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'page.dart';
import 'quiz_form.dart';

/// The classes taking [quiz]: ticks and Save, with Edit quiz's ID-digits rule.
Future<void> showClassPicker(BuildContext context, Quiz quiz) => showPaperSheet<void>(context, (_) => ClassPickerSheet(quiz.id));

typedef _Loaded = ({Quiz quiz, bool locked, Set<int> withSheets, List<ClassList> lists, List<Student> students, Set<int> assigned});

class ClassPickerSheet extends ConsumerStatefulWidget {
  const ClassPickerSheet(this.quizId, {super.key});

  final int quizId;

  @override
  ConsumerState<ClassPickerSheet> createState() => _ClassPickerSheetState();
}

class _ClassPickerSheetState extends ConsumerState<ClassPickerSheet> {
  QuizFormValues? _values;
  late Set<int> _start;
  late int _startDigits;
  Set<int>? _known; // the classes there were when New class was tapped: any other one comes back ticked
  String? _note; // the raise note, until the next change
  var _busy = false;

  @override
  void dispose() {
    _values?.dispose();
    super.dispose();
  }

  QuizFormValues _from(_Loaded d) {
    final spec = specOf(d.quiz)!;
    _start = {...d.assigned};
    final v = QuizFormValues(
      name: d.quiz.name,
      base: {...spec}..remove('name')..remove('sections'),
      sections: [for (final s in spec['sections'] as List) (s as Map).cast<String, dynamic>()],
      classIds: {...d.assigned},
    );
    _startDigits = v.digits;
    return v;
  }

  /// Ticks [added], raising the digits to fit them while no sheet is out. A raise only happens before the quiz is first printed, so
  /// the note asks for no reprint.
  void _tick(List<ClassChoice> added, {required bool locked}) {
    final v = _values!;
    v.classIds.addAll([for (final c in added) c.id]);
    v.raisedNote = null;
    if (!locked) v.raiseDigits(added);
    final longest = added.fold(0, (n, c) => c.longestId > n ? c.longestId : n);
    _note = v.raisedNote == null
        ? null
        : 'ID digits go up to $longest to fit ${joinNames([for (final c in added) if (c.longestId == longest) c.name])}.';
  }

  void _toggle(ClassChoice c, {required bool locked}) => setState(() {
        if (_values!.classIds.remove(c.id)) {
          _note = null;
        } else {
          _tick([c], locked: locked);
        }
      });

  Future<void> _save(QuizFormValues v) async {
    if (_busy) return;
    _busy = true;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final db = ref.read(dbProvider);
      await db.transaction(() async {
        if (v.digits != _startDigits) {
          final key = (await db.getQuiz(widget.quizId))!.keyJson;
          await updateQuizSpec(db, widget.quizId, v.spec); // refused once a sheet is out
          if (key != null) await db.setKey(widget.quizId, key); // only the ID columns moved: the key still fits
        }
        await db.setQuizClasses(widget.quizId, v.classIds.toList());
      });
      nav.pop();
    } catch (_) {
      nav.pop(); // close first: the snack bar would sit hidden behind the sheet
      messenger.showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) => Live<_Loaded?>(
        load: (db) async {
          final quiz = await db.getQuiz(widget.quizId);
          if (quiz == null) return null;
          final sheets = await db.sheetsFor(quiz.id);
          return (
            quiz: quiz,
            locked: AppDb.isLocked(quiz, scanned: sheets.isNotEmpty),
            withSheets: {for (final s in sheets) s.classListId},
            lists: await db.allClassLists(),
            students: await db.allStudents(),
            assigned: (await db.classesOf(quiz.id)).toSet(),
          );
        },
        builder: (context, d) {
          if (d == null) return const SizedBox.shrink();
          final p = context.palette;
          final v = _values ??= _from(d);
          final classes = [
            for (final c in d.lists)
              ClassChoice(
                list: c,
                detail: d.withSheets.contains(c.id) ? 'Has sheets, so it stays' : plural(d.students.where((s) => s.classListId == c.id).length, 'student'),
                longestId: longestId(d.students, c.id),
                onQuiz: d.withSheets.contains(c.id) || _start.contains(c.id),
                locked: d.withSheets.contains(c.id),
              ),
          ];
          final fresh = _known == null || ModalRoute.isCurrentOf(context) != true ? const <ClassChoice>[] : [for (final c in classes) if (!_known!.contains(c.id)) c];
          if (fresh.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || _known!.containsAll([for (final c in fresh) c.id])) return;
              setState(() {
                _known!.addAll([for (final c in fresh) c.id]);
                _tick(fresh, locked: d.locked);
              });
            });
          }
          return ListenableBuilder(
            listenable: v,
            builder: (context, _) {
              final live = {for (final c in classes) c.id};
              final ticked = v.classIds.intersection(live);
              final before = _start.intersection(live);
              final changed = ticked.length != before.length || !ticked.containsAll(before) || v.digits != _startDigits;
              final ids = idProblem(v, classes, locked: d.locked);
              final misfit = v.digits != _startDigits ? v.error : null;
              final problem = ids?.text ?? misfit;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Eyebrow(d.quiz.name, padding: EdgeInsets.zero),
                    const SizedBox(height: 4),
                    Semantics(header: true, child: Text('Classes', style: sheetText(23, weight: FontWeight.w800, color: p.ink))),
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 10),
                      child: Text('Tick the classes taking this quiz.', style: sheetText(14, color: p.muted)),
                    ),
                    for (final c in classes)
                      ClassChoiceRow(c,
                          key: ValueKey('pick-${c.name}'),
                          ticked: ticked.contains(c.id) || c.locked,
                          top: c != classes.first,
                          onTap: c.locked ? null : () => _toggle(c, locked: d.locked)),
                    InkWell(
                      onTap: () {
                        _known ??= live;
                        Navigator.push(context, MaterialPageRoute(builder: (_) => NewClassScreen(classCount: d.lists.length)));
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 52),
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                        child: Row(spacing: 12, children: [
                          SizedBox(width: 22, child: BoardIcons.plus(size: 18)),
                          Expanded(child: Text('New class', style: sheetText(15, weight: FontWeight.w700, color: p.ink))),
                          BoardIcons.chevronRight(size: 17, color: p.muted),
                        ]),
                      ),
                    ),
                    if (problem != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Semantics(liveRegion: true, child: FormError(problem, action: ids?.use == null ? null : UseDigitsButton(ids!.use!, onPressed: () => v.digits = ids.use!))),
                      )
                    else if (_note != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Semantics(liveRegion: true, child: Text(_note!, style: sheetText(13, color: p.muted).copyWith(height: 1.4))),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                  padding: const EdgeInsets.fromLTRB(gutter, 12, gutter, 24),
                  child: Row(spacing: 10, children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: sheetText(16, weight: FontWeight.w700)),
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                    ),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: sheetText(17, weight: FontWeight.w700)),
                        onPressed: changed && !(ids?.blocks ?? false) && misfit == null ? () => _save(v) : null,
                        child: const Text('Save'),
                      ),
                    ),
                  ]),
                ),
              ]);
            },
          );
        },
      );
}
