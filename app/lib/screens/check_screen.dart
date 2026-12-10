import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/tries.dart';
import '../data/quiz_data.dart';
import '../data/report.dart';
import '../engine/engine.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/remove_sheet_dialog.dart';
import '../widgets/answer_input.dart';
import '../widgets/bubble.dart';
import '../widgets/page.dart';
import '../widgets/retake_rule_sheet.dart';
import '../widgets/scan_cards.dart' show askKeepWhich;
import '../widgets/ruled.dart';
import 'scan_flow.dart' show ScanAnswer;
import 'scan_screen.dart';

/// One thing to check: a flag on a sheet, or (flag null) a sheet not matched to a student.
typedef _Item = (SheetView, Flag?);

String _join(List<String> xs) =>
    xs.length < 2 ? xs.join() : '${xs.sublist(0, xs.length - 1).join(', ')} and ${xs.last}';

/// The marks the engine flagged, as the question's own labels.
List<String> flagMarks(Flag f, Question q) {
  // A number's bubbles are digits (rows) in columns: the mark is the digit, not the column.
  final digits = q.readRule == 'digit_columns';
  return [
    for (final (r, c) in f.cells)
      if (digits ? r < q.rowLabels.length : c < q.colLabels.length) digits ? q.rowLabels[r] : q.colLabels[c]
  ];
}

/// The engine's reason in plain words, e.g. "C looks erased."
String flagWhat(Flag f, Question q) {
  final digits = q.readRule == 'digit_columns';
  final marks = flagMarks(f, q);
  final suggested = switch (f.suggestion) {
    List l => l.map((s) => '$s').toSet(),
    String s when digits => s.split('').toSet(),
    final s => {'$s'},
  };
  final erased = marks.where((m) => !suggested.contains(m)).toList();
  return switch (f.reason) {
    'erased' when erased.isNotEmpty => '${_join(erased)} ${erased.length == 1 ? 'looks' : 'look'} erased.',
    'multiple' when marks.length > 1 => '${_join(marks)} are ${marks.length == 2 ? 'both' : 'all'} filled.',
    'ambiguous' when marks.isNotEmpty => '${_join(marks)} ${marks.length == 1 ? 'is' : 'are'} lightly marked.',
    'circled' when marks.isNotEmpty => '${_join(marks)} ${marks.length == 1 ? 'looks' : 'look'} circled, not shaded.',
    'stroke' when marks.isNotEmpty => '${_join(marks)} ${marks.length == 1 ? 'has' : 'have'} an X or a check, not shading.',
    'blank' => 'Nothing is marked.',
    'faded' => fadedText,
    'invalid_rank' => 'The ranking does not add up.',
    'low_contrast' => 'Glare makes this hard to read.',
    _ => 'This mark is unclear.',
  };
}

/// A blank on a sheet whose printed black came out light (photocopy, dim light, overexposure): a light mark may be lost.
const fadedText = 'The print looks faded. Retake in better light, or check the blank answers.';

/// [flagWhat] and the question, e.g. "C looks erased. Which did Ben mean?"
String flagSentence(Flag f, Question q, String? studentName) => f.reason == 'faded'
    ? fadedText
    : '${flagWhat(f, q)} Which did ${studentName == null ? 'the student' : (studentName.contains(',') ? studentName.split(',').last : studentName).trim().split(' ').first} mean?';

/// Check problems one at a time: unclear marks, then students the app could not match.
class CheckScreen extends ConsumerStatefulWidget {
  const CheckScreen({super.key, required this.quizId, required this.classListId, this.onlySheetId});

  final int quizId;
  final int classListId;

  /// Check just this sheet, and go back when it is done.
  final int? onlySheetId;

  @override
  ConsumerState<CheckScreen> createState() => _CheckScreenState();
}

class _CheckScreenState extends ConsumerState<CheckScreen> {
  var _popped = false;
  var _done = 0; // checked in this visit, for "1 of 3"
  String? _itemKey;
  Object? _choice;
  final _text = TextEditingController(), _search = TextEditingController();

  AppDb get _db => ref.read(dbProvider);

  /// Resets the choice to the engine's suggestion when a new item comes up.
  void _start(String key, Flag? f) {
    if (key == _itemKey) return;
    _itemKey = key;
    _search.clear();
    _choice = f?.suggestion is List ? List.of(f!.suggestion as List) : f?.suggestion;
    _text.text = switch (f?.suggestion) { null => '', List l => l.join(', '), final s => '$s' };
  }

  Future<void> _resolve(SheetView s, Flag f, Object? response) async {
    final resolved = jsonDecode(s.row.resolvedJson) as Map<String, dynamic>..[f.questionId] = response;
    await _db.setResolved(s.row.id, jsonEncode(resolved));
    setState(() => _done++);
  }

  Future<void> _pick(SheetView s, Student student) async {
    // the tries are the student's across the original and its retake quizzes; the question is about this quiz only
    final others = [for (final r in await sheetsOfStudent(_db, widget.quizId, student.id)) if (r.id != s.row.id) r];
    final here = [for (final r in others) if (r.quizId == widget.quizId) r];
    final typed = await _db.typedResultFor(widget.quizId, student.id);
    if (typed != null) {
      // a scan never replaces or hides a typed result unasked; Keep the typed leaves the sheet unmatched
      final quiz = await _db.getQuiz(widget.quizId);
      if (quiz == null || !mounted) return;
      final keepScan = await askKeepWhich(context, firstName: firstNameOf(student.name), typed: typed, quiz: quiz);
      if (keepScan != true) return;
      await _db.transaction(() async {
        await _db.deleteSheet(typed.id);
        await _db.setSheetStudent(s.row.id, student.id);
      });
    } else if (here.isNotEmpty) {
      if (!mounted) return;
      final choice = await askReplace(context, lastFirst(student.name),
          firstAt: others.first.createdAt, lastAt: others.last.createdAt, newAt: s.row.createdAt, tries: others.length, replaceNo: others.indexOf(here.last) + 1);
      if (choice == null) return;
      // a retake needs the quiz's rule first; Back leaves the sheet as it was
      if (choice == ScanAnswer.saveRetake) {
        try {
          final quiz = await _db.getQuiz(widget.quizId);
          if (quiz == null || !mounted || !await ensureRetakeRule(context, _db, quiz, action: 'Save as retake')) return;
        } catch (_) {
          // nothing is saved without its rule: say so, and the sheet stays as it was
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't do that. Try again.")));
          return;
        }
      }
      // Keep the first: this sheet goes. Replace: the latest earlier try on this quiz goes. Save as retake: nothing goes.
      await _db.transaction(() async {
        if (choice == ScanAnswer.keepFirst) return _db.deleteSheet(s.row.id);
        if (choice == ScanAnswer.replace) await _db.deleteSheet(here.last.id);
        await _db.setSheetStudent(s.row.id, student.id);
      });
    } else {
      await _db.setSheetStudent(s.row.id, student.id);
    }
    setState(() => _done++);
  }

  Future<void> _remove(SheetView s) async {
    if (await removeSheet(context, _db, s, quizId: widget.quizId) && mounted) setState(() => _done++);
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!;
        return (
          templateOf(quiz),
          await sheetViews(db, quiz, classListId: widget.classListId, withCrop: true), // the name photo shows on the match page
          await db.getClassList(widget.classListId),
          await db.studentsIn(widget.classListId),
        );
      },
      builder: (context, (Template, List<SheetView>, ClassList, List<Student>) data) {
        final (t, sheets, list, students) = data;
        final items = <_Item>[
          for (final s in sheets)
            if (widget.onlySheetId == null || s.row.id == widget.onlySheetId) ...[
            if (s.student == null) (s, null),
            for (final f in s.openFlags) (s, f),
          ]
        ];
        if (items.isEmpty && widget.onlySheetId != null) {
          if (!_popped) {
            _popped = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? Navigator.maybePop(context) : null);
          }
          return const Scaffold();
        }
        if (items.isEmpty) {
          return TitledPage(
            title: 'Check',
            body: const EmptyNote('Nothing left to check.'),
            bottom: FilledButton.icon(
                onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.check), label: const Text('Done')),
          );
        }
        final (sheet, flag) = items.first;
        _start('${sheet.row.id}-${flag?.questionId}', flag);
        final progress = '${_done + 1} of ${_done + items.length} to check';
        return flag == null
            ? _matchPage(sheet, list, students, sheets, progress)
            : _flagPage(sheet, flag, t.question(flag.questionId), progress, items.length - 1);
      },
    );
  }

  Widget _photo(Uint8List? png, String label, {double height = 96}) => Container(
        margin: const EdgeInsets.fromLTRB(gutter, 12, gutter, 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          // White on purpose: the photo is of a real paper sheet.
          color: png == null ? context.palette.paper : Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        child: png == null
            ? Text('No photo of this part of the sheet.', style: sheetText(15, weight: FontWeight.w700, color: context.palette.ink))
            : Semantics(
                label: label,
                image: true,
                child: Image.memory(png, height: height, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
              ),
      );

  Widget _flagPage(SheetView s, Flag f, Question q, String progress, int left) {
    final kind = switch (q.answerType) {
      'options' || 'true_false' || 'ordinal_scale' => 'single',
      'multi_select' => 'multi',
      'ranking' => 'rank',
      _ when q.readRule == 'digit_columns' => 'digits',
      _ => 'text',
    };
    final order = rankingOrder(q, _choice);
    final canGoOn = switch (kind) {
      'single' => _choice != null,
      'multi' => _choice is List && (_choice as List).isNotEmpty,
      'rank' => !order.contains(null),
      'digits' => fitsDigitColumns(q, _text.text), // not the engine's guess with a "?" in it
      _ => _text.text.trim().isNotEmpty,
    };
    Object? answer() => switch (kind) {
          'digits' => _text.text,
          'text' => [for (final x in _text.text.split(',')) if (x.trim().isNotEmpty) x.trim()],
          'rank' => order,
          _ => _choice,
        };
    return TitledPage(
      title: 'Check ${f.questionId.toUpperCase()}',
      subtitle: s.student == null ? progress : '${lastFirst(s.student!.name)}, $progress',
      body: ListView(
        children: [
          _photo(s.crops[f.questionId], 'Close-up of the marks'),
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              Icon(Icons.flag_outlined, size: 20, color: context.palette.ink),
              Expanded(child: Text(flagSentence(f, q, s.student?.name), style: sheetText(15))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16), // 16 + the bubble's 2 dp inset = 18
            child: switch (kind) {
              'rank' => Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: RankingInput(question: q, order: order, onChanged: (o) => setState(() => _choice = o)),
                ),
              'text' || 'digits' => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: TextField(
                    controller: _text,
                    decoration: InputDecoration(
                      labelText: 'Answer',
                      helperText: kind == 'digits' ? null : 'Separate with commas',
                    ),
                    keyboardType: kind == 'digits' && q.answerType == 'numerical' ? TextInputType.number : null,
                    inputFormatters: kind == 'digits' ? digitColumnsFormatters(q) : null,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              _ => Wrap(
                    children: [
                      for (final label in q.colLabels)
                        Bubble(
                          label: label,
                          size: 44,
                          state: (_choice is List ? (_choice as List).contains(label) : _choice == label)
                              ? BubbleState.filled
                              : BubbleState.empty,
                          onTap: () => setState(() {
                            if (kind == 'multi') {
                              final l = [...(_choice as List? ?? const [])];
                              l.contains(label) ? l.remove(label) : l.add(label);
                              _choice = l..sort();
                            } else {
                              _choice = label;
                            }
                          }),
                        ),
                    ],
                  ),
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: () => _resolve(s, f, null),
                  icon: const Icon(Icons.block_outlined),
                  label: const Text('Leave blank')),
            ),
          ),
        ],
      ),
      bottom: FilledButton.icon(
        onPressed: canGoOn ? () => _resolve(s, f, answer()) : null,
        icon: Icon(left == 0 ? Icons.check : Icons.arrow_forward),
        label: Text(left == 0 ? 'Done' : 'Next ($left left)'),
      ),
    );
  }

  Widget _matchPage(SheetView s, ClassList list, List<Student> students, List<SheetView> sheets, String progress) {
    final read = s.responses['student_id'];
    final scanned = {for (final v in sheets) ?v.student?.id};
    final shown = students.where((st) => matchesStudent(st, _search.text));
    return TitledPage(
      title: 'Who is this?',
      subtitle: progress,
      body: ListView(
        children: [
          _photo(s.row.nameCrop, 'Photo of the name the student wrote', height: 56),
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 6, gutter, 6),
            child: Text(
              read is String && read.isNotEmpty
                  ? 'Student ID $read is not on ${list.name}.'
                  : 'The Student ID could not be read.',
              style: sheetText(15),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(labelText: 'Find a student', prefixIcon: Icon(Icons.search)),
              onChanged: (_) => setState(() {}),
            ),
          ),
          RuledList(rows: [
            for (final st in shown)
              RuledRow(
                icon: Icons.person_outline,
                title: Text(lastFirst(st.name)),
                subtitle: Text(scanned.contains(st.id) ? '${st.studentId}, already scanned' : st.studentId),
                onTap: () => _pick(s, st),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: () => _remove(s),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove this sheet')),
            ),
          ),
        ],
      ),
    );
  }
}
