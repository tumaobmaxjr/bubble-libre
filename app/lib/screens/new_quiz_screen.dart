import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/quiz_data.dart';
import '../data/quiz_defaults.dart';
import '../theme.dart';
import '../widgets/board_icons.dart';
import '../widgets/leave_guard.dart';
import '../widgets/page.dart';
import '../widgets/quiz_form.dart';
import 'key_screen.dart';
import 'quiz_screen.dart';

enum _KeyMethod { typeIn, scan, later }

/// A new quiz: its questions, pass mark, classes, date and how the key will be set.
class NewQuizScreen extends ConsumerStatefulWidget {
  const NewQuizScreen({super.key, @visibleForTesting this.today, this.from, this.initialClassId, this.retake = false});

  final DateTime? today;

  /// Duplicate: start from this quiz's questions, key, pass mark and classes. Nothing exists until it is saved.
  final Quiz? from;

  /// With [from]: a retake quiz of its original (itself, or the original it is a retake of), not a plain copy.
  final bool retake;

  /// A class to start with ticked: New quiz from a class.
  final int? initialClassId;

  @override
  ConsumerState<NewQuizScreen> createState() => _NewQuizScreenState();
}

class _NewQuizScreenState extends ConsumerState<NewQuizScreen> {
  QuizFormValues? _values; // once the paper size is known
  late String _opened; // [_filled] as it opened
  String _filled(QuizFormValues v) => '${v.filled}${_keyMethod.name}';
  late var _keyMethod = widget.from?.keyJson == null ? _KeyMethod.typeIn : _KeyMethod.later; // a copied key is already set
  var _fromHasKey = false; // any set's, once loaded
  var _busy = false; // a second tap must not make a second quiz
  var _revealed = false; // a save was tapped with something wrong

  @override
  void dispose() {
    _values?.dispose();
    super.dispose();
  }

  /// The id the quiz is created with, picked when the form loads so the preview shows its markers and footer.
  int? _nextId;

  /// The original this is a retake quiz of, and how many retake quizzes it has, once loaded.
  ({Quiz original, int made})? _retakeOf;

  String _name(Quiz q) {
    final r = _retakeOf;
    if (r == null) return '${q.name} (copy)';
    return r.made == 0 ? '${r.original.name} retake' : '${r.original.name} retake ${r.made + 1}';
  }

  /// Classes ticked from the start (from a class, or a copy) raise the digits as a tick would.
  QuizFormValues _start(String paper, List<int> classes, List<ClassChoice> choices, QuizDefaults? last, int sets) {
    final v = _prefilled(paper, classes, last)..sets = sets;
    return v..raiseDigits([for (final c in choices) if (v.classIds.contains(c.id)) c]);
  }

  QuizFormValues _prefilled(String paper, List<int> classes, QuizDefaults? last) {
    final d = widget.today ?? DateTime.now();
    if (widget.from case final q?) {
      final spec = specOf(q)!;
      return QuizFormValues(
        name: _name(q),
        base: {...spec}..remove('name')..remove('sections'),
        sections: [for (final x in spec['sections'] as List) (x as Map).cast<String, dynamic>()],
        passPercent: q.passPercent,
        classIds: classes.toSet(),
        date: DateTime(d.year, d.month, d.day),
      );
    }
    // a plain new quiz starts from the last quiz made; opened from a class, that class replaces the remembered ones
    if (last != null) _keyMethod = _KeyMethod.values.byName(last.keyMethod);
    final v = QuizFormValues(
      base: {'paper': last?.paper ?? paper, 'student_id_digits': last?.digits ?? 6},
      sections: [
        {'type': 'options', 'options': 4, 'count': 20, if (last?.points case final pts? when pts != 1) 'points': pts}
      ],
      passPercent: last?.passPercent ?? 70,
      date: DateTime(d.year, d.month, d.day),
      classIds: widget.initialClassId != null ? {widget.initialClassId!} : last?.classIds.toSet(),
    );
    if ((last?.perPage ?? 1) > 1 && v.fitsPerPage(last!.perPage)) v.perPage = last.perPage; // one that no longer fits stays 1
    return v;
  }

  /// In one transaction, so a failure cannot leave a quiz without its pass mark or classes.
  /// A duplicate keeps its key only while its questions are the same ones: a key for other questions scores wrongly.
  bool _keepsKey(QuizFormValues v) {
    final q = widget.from;
    return q != null && _fromHasKey && sameLayout(v.sections, [for (final x in specOf(q)!['sections'] as List) (x as Map).cast<String, dynamic>()]);
  }

  /// Makes the quiz, then remembers its settings for the next new quiz (spec 2026-12-15).
  Future<int> _create(QuizFormValues v) async {
    final db = ref.read(dbProvider);
    final id = await _write(v);
    // a duplicate or retake follows another quiz: it is not what the next plain new quiz should start from
    if (widget.from != null || widget.retake) return id;
    await saveQuizDefaults(db, (
      classIds: v.classIds.toList(),
      passPercent: v.passPercent,
      keyMethod: _keyMethod.name,
      digits: v.digits,
      perPage: v.perPage,
      paper: v.paper,
      points: v.simple ? v.sections.single['points'] as num? : null,
    ));
    return id;
  }

  Future<int> _write(QuizFormValues v) {
    final db = ref.read(dbProvider);
    return db.transaction(() async {
      final id = await createQuiz(db, v.spec, quizDate: v.date, id: _nextId, retakeOf: _retakeOf?.original.id);
      await db.setPassPercent(id, v.passPercent);
      await db.setQuizClasses(id, v.classIds.toList());
      await db.setSetCount(id, v.sets);
      if (_keepsKey(v)) {
        final keys = await keysOf(db, widget.from!);
        for (final l in keys.letters.take(v.sets)) {
          if (keys.jsonOf(l) case final key?) await db.setSetKey(id, l, jsonEncode({...jsonDecode(key) as Map<String, dynamic>, 'template_id': id}));
        }
      }
      return id;
    });
  }

  /// A retake quiz points at the original, never at another retake quiz.
  Future<({Quiz original, int made})?> _loadRetake(AppDb db) async {
    final from = widget.from;
    if (!widget.retake || from == null) return null;
    final original = (from.retakeOf == null ? null : await db.getQuiz(from.retakeOf!)) ?? await db.getQuiz(from.id) ?? from;
    return (original: original, made: (await db.retakesOf(original.id)).length);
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

  Future<void> _createAndPrint(QuizFormValues v) => _guarded(() async {
        final db = ref.read(dbProvider);
        final messenger = ScaffoldMessenger.of(context);
        final id = await _create(v);
        final quiz = (await db.getQuiz(id))!;
        if (!mounted) return;
        await printQuiz(ref, messenger, quiz, navigator: Navigator.of(context));
        if (!mounted) return;
        final nav = Navigator.of(context);
        nav.pushReplacement(MaterialPageRoute(builder: (_) => QuizScreen(quizId: id)));
        if (_keyMethod == _KeyMethod.scan) nav.push(MaterialPageRoute(builder: (_) => KeyScreen(quizId: id, start: KeyStart.scan)));
      });

  /// Type it in now: the key comes first and prints from its own screen (#14).
  Future<void> _createThenKey(QuizFormValues v) => _guarded(() async {
        final db = ref.read(dbProvider);
        final messenger = ScaffoldMessenger.of(context);
        final id = await _create(v);
        if (!mounted) return;
        final nav = Navigator.of(context);
        nav.pushReplacement(MaterialPageRoute(builder: (_) => QuizScreen(quizId: id)));
        // not awaited: this form is gone by the time the teacher comes back from the key
        nav.push(MaterialPageRoute(builder: (_) => KeyScreen(quizId: id, start: KeyStart.typeIn, thenPrint: true))).then((_) async {
          final quiz = await db.getQuiz(id);
          if (quiz == null || !(await keysOf(db, quiz)).none) return;
          messenger.showSnackBar(SnackBar(content: Text('${quiz.name} is saved without a key. Set the key, then print, from the quiz.')));
        });
      });

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final students = await db.allStudents();
        return (
          await db.getPref('paper'),
          [
            for (final c in await db.allClassLists()) (c, students.where((s) => s.classListId == c.id).length, longestId(students, c.id)),
          ],
          widget.from == null ? <int>[] : await db.classesOf(widget.from!.id),
          await db.nextTemplateId(), // what createQuiz will pick, so the preview has the real markers and footer
          await _loadRetake(db),
          widget.from == null && !widget.retake ? await loadQuizDefaults(db) : null,
          widget.from == null ? null : await keysOf(db, widget.from!),
        );
      },
      builder: (context, (String?, List<(ClassList, int, int)>, List<int>, int, ({Quiz original, int made})?, QuizDefaults?, QuizKeys?) data) {
        final (savedPaper, lists, fromClasses, nextId, retake, last, fromKeys) = data;
        if (_values == null && fromKeys != null && !fromKeys.none) {
          _fromHasKey = true;
          _keyMethod = _KeyMethod.later; // a copied key is already set
        }
        _nextId = nextId;
        _retakeOf ??= retake; // the name and the original are fixed when the form starts
        final region = defaultPaper(View.of(context).platformDispatcher.locale);
        final choices = [
          for (final (c, size, longest) in lists)
            ClassChoice(list: c, detail: plural(size, 'student'), longestId: longest),
        ];
        if (_values == null) {
          _values = _start(savedPaper ?? region, fromClasses, choices, last, fromKeys?.letters.length ?? 1);
          _opened = _filled(_values!);
        }
        final v = _values!;
        return LeaveGuard(
          changed: () => !_busy && _filled(v) != _opened, // while it prints, the quiz is already made
          lost: 'Your changes will be lost.',
          child: ListenableBuilder(
          listenable: v,
          builder: (context, _) {
            final ids = idProblem(v, choices)?.text;
            return FormPage(
              closeLabel: 'Close and discard',
              centered: true,
              title: 'New quiz',
              primary: 'Create quiz',
              onPrimary: v.noteChecking ? null : () => _keyMethod == _KeyMethod.typeIn ? _createThenKey(v) : _createAndPrint(v),
              problems: v.problems(count: v.error, classes: ids != null),
              revealed: _revealed,
              onReveal: () => setState(() => _revealed = true),
              children: [
                if (_retakeOf case final r?) _RetakeNote(r.original, [for (final (c, _, _) in lists) if (v.classIds.contains(c.id)) c.name]),
                QuizForm(
                  values: v,
                  templateId: nextId,
                  editing: false,
                  countError: v.error,
                  revealed: _revealed,
                  classes: choices,
                  keyMethod: _keyMethodRows(),
                  keySummary: switch (_keyMethod) {
                    _KeyMethod.typeIn => 'type it in',
                    _KeyMethod.scan => 'scan a key sheet',
                    _KeyMethod.later => _keepsKey(v)
                        ? 'copied from ${widget.from!.name}${_retakeOf == null ? '' : ' · change it if the questions change'}'
                        : 'set it later',
                  },
                ),
              ],
            );
          },
          ),
        );
      },
    );
  }

  Widget _keyMethodRows() {
    final p = context.palette;
    Widget row(_KeyMethod method, String title, String subtitle) => MergeSemantics(child: InkWell(
          onTap: () => setState(() => _keyMethod = method),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(spacing: 12, children: [
              SizedBox(width: 20, height: 20, child: Radio<_KeyMethod>(value: method, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: sheetText(15, weight: FontWeight.w700)),
                  Text(subtitle, style: sheetText(12, color: p.muted)),
                ]),
              ),
            ]),
          ),
        ));
    return RadioGroup<_KeyMethod>(
      groupValue: _keyMethod,
      onChanged: (m) => setState(() => _keyMethod = m!),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row(_KeyMethod.typeIn, 'Type it in now', 'Tap each right answer'),
        row(_KeyMethod.scan, 'Scan a key sheet', 'Fill in one sheet, then scan it'),
        row(_KeyMethod.later, 'Set it later', 'Add it before you scan'),
      ]),
    );
  }
}

/// "Retake of {Quiz}." and where its scores count, above the form.
class _RetakeNote extends StatelessWidget {
  const _RetakeNote(this.original, this.classes);
  final Quiz original;
  final List<String> classes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final rule = switch (original.retakeRule) { 'highest' => ' Highest counts.', 'latest' => ' Latest counts.', _ => '' };
    final style = sheetText(14, color: p.ink).copyWith(height: 1.45);
    return Container(
      margin: const EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: BoardIcons.retake(size: 18, color: p.ink)),
        Expanded(
          child: Text.rich(TextSpan(style: style, children: [
            TextSpan(text: 'Retake of ${original.name}.', style: style.copyWith(fontWeight: FontWeight.w700)),
            TextSpan(text: ' Scores count as tries for the same students${classes.isEmpty ? '' : ' in ${joinNames(classes)}'}.$rule'),
          ])),
        ),
      ]),
    );
  }
}
