import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import '../widgets/page.dart';
import '../widgets/quiz_form.dart';
import '../widgets/ruled.dart';
import 'key_screen.dart';
import 'quiz_screen.dart';

enum _KeyMethod { typeIn, scan, later }

/// A new quiz: its questions, pass mark, classes, date and how the key will be set.
class NewQuizScreen extends ConsumerStatefulWidget {
  const NewQuizScreen({super.key, @visibleForTesting this.today, this.initialClassId});

  final DateTime? today;

  /// A class to start with ticked: New quiz from a class.
  final int? initialClassId;

  @override
  ConsumerState<NewQuizScreen> createState() => _NewQuizScreenState();
}

class _NewQuizScreenState extends ConsumerState<NewQuizScreen> {
  QuizFormValues? _values; // once the paper size is known
  var _keyMethod = _KeyMethod.typeIn;
  var _busy = false; // a second tap must not make a second quiz

  @override
  void dispose() {
    _values?.dispose();
    super.dispose();
  }

  QuizFormValues _start(String paper) {
    final d = widget.today ?? DateTime.now();
    return QuizFormValues(
      base: {'paper': paper, 'student_id_digits': 6},
      sections: const [{'type': 'options', 'options': 4, 'count': 20}],
      date: DateTime(d.year, d.month, d.day),
      classIds: widget.initialClassId == null ? null : {widget.initialClassId!},
    );
  }

  /// In one transaction, so a failure cannot leave a quiz without its pass mark or classes.
  Future<int> _create(QuizFormValues v) {
    final db = ref.read(dbProvider);
    return db.transaction(() async {
      final id = await createQuiz(db, v.spec, quizDate: v.date);
      await db.setPassPercent(id, v.passPercent);
      await db.setQuizClasses(id, v.classIds.toList());
      return id;
    });
  }

  Future<void> _guarded(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } finally {
      _busy = false;
    }
  }

  Future<void> _saveDraft(QuizFormValues v) => _guarded(() async {
        await _create(v);
        if (mounted) Navigator.pop(context);
      });

  Future<void> _createAndPrint(QuizFormValues v) => _guarded(() async {
        final db = ref.read(dbProvider);
        final messenger = ScaffoldMessenger.of(context);
        final id = await _create(v);
        final quiz = (await db.getQuiz(id))!;
        if (!mounted) return;
        await printQuiz(ref, messenger, quiz);
        if (!mounted) return;
        final nav = Navigator.of(context);
        nav.pushReplacement(MaterialPageRoute(builder: (_) => QuizScreen(quizId: id)));
        final start = switch (_keyMethod) {
          _KeyMethod.typeIn => KeyStart.typeIn,
          _KeyMethod.scan => KeyStart.scan,
          _KeyMethod.later => null,
        };
        if (start != null) nav.push(MaterialPageRoute(builder: (_) => KeyScreen(quizId: id, start: start)));
      });

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final students = await db.allStudents();
        return (
          await db.getPref('paper'),
          [
            for (final c in await db.allClassLists()) (c, students.where((s) => s.classListId == c.id).length),
          ],
        );
      },
      builder: (context, (String?, List<(ClassList, int)>) data) {
        final (savedPaper, lists) = data;
        final region = defaultPaper(View.of(context).platformDispatcher.locale);
        final v = _values ??= _start(savedPaper ?? region);
        return ListenableBuilder(
          listenable: v,
          builder: (context, _) {
            final ready = v.error == null && v.trimmedName.isNotEmpty;
            return FormPage(
              closeLabel: 'Close and discard',
              note: 'Takes about a minute',
              title: 'New quiz',
              summary: v.error != null ? FormError(v.error!) : Text(_summary(v, lists), style: sheetText(13, weight: FontWeight.w500, color: context.palette.muted)),
              secondary: 'Save draft',
              onSecondary: ready ? () => _saveDraft(v) : null,
              primary: 'Create and print',
              onPrimary: ready ? () => _createAndPrint(v) : null,
              children: [
                QuizForm(
                  values: v,
                  heading: v.trimmedName.isEmpty ? 'New quiz' : 'New quiz · ${v.trimmedName}',
                  editing: false,
                  countError: v.error,
                  classes: [
                    for (final (i, (c, size)) in lists.indexed)
                      ClassChoice(list: c, detail: plural(size, 'student'), shownFirst: i < 3),
                  ],
                  keyMethod: _keyMethodRows(),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// The PDF is one sheet to photocopy, so the footer says that rather than a sheet per student.
  String _summary(QuizFormValues v, List<(ClassList, int)> lists) {
    final chosen = lists.where((l) => v.classIds.contains(l.$1.id)); // not classIds: one may be deleted from under the form
    final students = chosen.fold(0, (n, l) => n + l.$2);
    return [
      plural(totalQuestions(v.sections), 'question'),
      if (chosen.isEmpty) 'no class yet' else ...[plural(chosen.length, 'class', 'classes'), plural(students, 'student')],
      'prints 1 sheet on ${paperName(v.base)}',
    ].join(' · ');
  }

  Widget _keyMethodRows() {
    RuledRow row(_KeyMethod method, String title, String subtitle) => RuledRow(
          leading: SizedBox(width: 32, child: Radio<_KeyMethod>(value: method)),
          title: Text(title, style: sheetText(17, weight: FontWeight.w700)),
          subtitle: Text(subtitle),
          onTap: () => setState(() => _keyMethod = method),
        );
    return RadioGroup<_KeyMethod>(
      groupValue: _keyMethod,
      onChanged: (m) => setState(() => _keyMethod = m!),
      child: RuledList(rows: [
        row(_KeyMethod.typeIn, 'Type it in now', 'Tap the correct letter for each question'),
        row(_KeyMethod.scan, 'Scan a key sheet', 'Fill in one sheet yourself and photograph it'),
        row(_KeyMethod.later, 'Set it later', 'You can print sheets now and add the key before scanning'),
      ]),
    );
  }
}
