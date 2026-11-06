import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/grade.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../engine/capture.dart';
import '../engine/engine.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/answer_input.dart';
import '../widgets/camera_pane.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';
import '../widgets/scan_cards.dart' show cantReadText;
import 'item_analysis_screen.dart';

const _recordOnly = {'matrix', 'ordinal_scale'}; // recorded, not scored (spec)

bool _scored(Question q) => q.answerType != 'code' && !_recordOnly.contains(q.answerType);

bool _empty(Object? a) => a == null || a == '' || (a is List && (a.isEmpty || a.contains(null))); // null: an unplaced rank

String _show(Object? a) => a is List ? a.join(', ') : '$a';

bool _letters(Question q) => q.answerType != 'numerical' && q.answerType != 'ranking';

String _number(Question q) => q.label.replaceAll('.', '');

/// "A6 · B5 · C5 · D4": each choice the key can use, in sheet order, and how often it does.
String _spread(List<Question> questions, Map<String, Object?> answers) {
  final counts = <String, int>{};
  for (final q in questions.where(_letters)) {
    for (final label in q.colLabels) {
      final a = answers[q.id];
      counts[label] = (counts[label] ?? 0) + ((a is List ? a.contains(label) : a == label) ? 1 : 0);
    }
  }
  return counts.isEmpty ? '—' : [for (final MapEntry(:key, :value) in counts.entries) '$key$value'].join(' · ');
}

/// The two questions most missed, ties to the earliest; one that everyone got right is not hard.
List<ItemStat> _hardest(List<ItemStat> items) {
  final missed = [for (final i in items) if (i.right < i.counted) i];
  // sort is not stable, so break ties by question order explicitly.
  missed.sort((a, b) => a.percent != b.percent ? a.percent.compareTo(b.percent) : items.indexOf(a).compareTo(items.indexOf(b)));
  return missed.take(2).toList();
}

/// How the screen opens when the quiz has no key yet.
enum KeyStart { choose, typeIn, scan }

/// The answer key, scanned from a filled sheet or typed in. Nothing is saved until every
/// scored question has an answer the teacher has seen.
class KeyScreen extends ConsumerStatefulWidget {
  const KeyScreen({super.key, required this.quizId, this.start = KeyStart.choose});

  final int quizId;
  final KeyStart start;

  @override
  ConsumerState<KeyScreen> createState() => _KeyScreenState();
}

class _KeyScreenState extends ConsumerState<KeyScreen> {
  Map<String, Object?>? _answers; // null until scanned, typed or loaded
  final _toFix = <String>{};
  var _generation = 0; // new text fields after each scan or Type it in
  var _started = false;

  void _loadSaved(Quiz quiz, Template t) {
    final saved = (jsonDecode(quiz.keyJson!) as Map<String, dynamic>)['questions'] as Map<String, dynamic>;
    _answers = {for (final q in t.questions.where(_scored)) q.id: (saved[q.id] as Map?)?['answer']};
    _toFix.addAll([for (final MapEntry(:key, :value) in _answers!.entries) if (_empty(value)) key]);
  }

  void _beginTyping(Template t) {
    _generation++;
    _answers = {for (final q in t.questions.where(_scored)) q.id: null};
    _toFix
      ..clear()
      ..addAll(_answers!.keys);
  }

  void _typeIn(Template t) => setState(() => _beginTyping(t));

  Future<void> _scan(Template t) async {
    final outcome = await Navigator.push<ScanOutcome>(
        context, MaterialPageRoute(builder: (_) => _KeyCaptureScreen(template: t)));
    if (outcome == null) return;
    final (:key, :toFix) = keyFromScan(outcome, t);
    final questions = key['questions'] as Map<String, dynamic>;
    setState(() {
      _generation++;
      _answers = {for (final q in t.questions.where(_scored)) q.id: (questions[q.id] as Map?)?['answer']};
      _toFix
        ..clear()
        ..addAll(toFix);
    });
  }

  void _set(String qid, Object? answer) => setState(() {
        _answers![qid] = answer;
        _empty(answer) ? _toFix.add(qid) : _toFix.remove(qid);
      });

  Future<void> _save(Quiz quiz, Template t) async {
    await ref.read(dbProvider).setKey(
        quiz.id,
        jsonEncode({
          'template_id': quiz.id,
          'questions': {
            for (final q in t.questions)
              if (_scored(q))
                q.id: {'answer': _answers![q.id]}
              else if (_recordOnly.contains(q.answerType))
                q.id: {'scoring': 'record_only'},
          },
        }));
    if (mounted) Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!;
        return (quiz, await sheetViews(db, quiz));
      },
      builder: (context, (Quiz, List<SheetView>) data) {
        final (quiz, sheets) = data;
        final t = templateOf(quiz);
        if (_answers == null && quiz.keyJson != null) _loadSaved(quiz, t);
        if (_answers == null && !_started) {
          _started = true;
          if (widget.start == KeyStart.typeIn) _beginTyping(t);
          if (widget.start == KeyStart.scan) WidgetsBinding.instance.addPostFrameCallback((_) => _scan(t));
        }
        final answers = _answers;
        if (answers == null) {
          return TitledPage(
            title: 'Answer key',
            subtitle: quiz.name,
            body: const EmptyNote('Fill in one sheet with the right answers and scan it, or type the answers in.'),
            bottom: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                FilledButton.icon(
                    onPressed: () => _scan(t),
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Scan the answer sheet')),
                OutlinedButton.icon(
                    onPressed: () => _typeIn(t),
                    icon: const Icon(Icons.keyboard_outlined),
                    label: const Text('Type it in')),
              ],
            ),
          );
        }
        final questions = t.questions.where(_scored).toList();
        final p = context.palette;
        final finished = [for (final s in sheets) if (s.score != null) s];
        final hard = {
          for (final i in _hardest([for (final i in itemAnalysis(sheets, t)) if (answers.containsKey(i.questionId)) i]))
            i.questionId: i
        };
        final set = questions.where((q) => !_empty(answers[q.id])).length;
        final classes = {for (final s in sheets) s.row.classListId}.length;
        final rows = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              const Eyebrow('Answer key', padding: EdgeInsets.zero),
              Text(quiz.name,
                  style: sheetText(30, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: -0.6, height: 1.15)),
              if (_toFix.isNotEmpty) Text('${_toFix.length} to fix', style: sheetText(13, color: p.muted)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _Strip(answersSet: '$set / ${questions.length}', spread: _spread(questions, answers), rescores: sheets.length),
          ),
          if (sheets.isNotEmpty)
            NoteBox(
              'Changing a letter re-scores the ${plural(sheets.length, 'sheet')} already scanned.'
              '${hard.isEmpty ? '' : ' Yellow rows were the hardest for ${classes == 1 ? 'this class' : 'these classes'}.'}',
              size: 13,
              margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Tap the correct letter', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
              if (questions.length > 10)
                Text('Scroll for Q${_number(questions[10])}–${_number(questions.last)}', style: sheetText(12, color: p.muted)),
            ]),
          ),
        ];
        return Scaffold(
          appBar: AppBar(actions: [
            if (finished.isNotEmpty)
              OutlinedButton(
                style: OutlinedButton.styleFrom(textStyle: sheetText(15, weight: FontWeight.w700)),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ItemAnalysisScreen(quizId: quiz.id, classListId: latestSheet(finished)!.classListId))),
                child: const Text('Hard items'),
              ),
            const SizedBox(width: 12),
          ]),
          body: SafeArea(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 18),
                  itemCount: rows.length + questions.length,
                  itemBuilder: (context, i) {
                    if (i < rows.length) return rows[i];
                    final q = questions[i - rows.length];
                    return _row(q, answers[q.id], hard: hard[q.id], last: q == questions.last);
                  },
                ),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(spacing: 10, children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 56)),
                      onPressed: () => _scan(t),
                      child: const Text('Scan key sheet'),
                    ),
                  ),
                  Expanded(
                    child: FilledButton(
                      onPressed: _toFix.isEmpty ? () => _save(quiz, t) : null,
                      child: const Text('Save key'),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _row(Question q, Object? answer, {ItemStat? hard, required bool last}) {
    final p = context.palette;
    final multi = q.answerType == 'multi_select';
    final letters = _letters(q);
    final inline = letters && q.colLabels.length <= 4; // five pills leave no room for "9 of 32" on a phone
    final rule = BorderSide(color: p.hairline);
    final note = hard == null
        ? null
        : Text('${hard.right} of ${hard.counted}\nright',
            textAlign: TextAlign.right, style: sheetText(11, weight: FontWeight.w700, color: p.muted));
    final input = letters
        ? Semantics(
            container: true,
            label: 'Correct answer for question ${_number(q)}${hard == null ? '' : ', one of the hardest questions'}',
            child: Wrap(spacing: 2, runSpacing: 2, children: [
              for (final label in q.colLabels)
                _LetterPill(
                  label: label,
                  selected: answer is List ? answer.contains(label) : answer == label,
                  radio: !multi,
                  onTap: () {
                    if (!multi) return _set(q.id, label);
                    final l = [...(_answers![q.id] as List? ?? const [])]; // now, not as built: taps can come between builds
                    l.contains(label) ? l.remove(label) : l.add(label);
                    _set(q.id, l..sort());
                  },
                ),
            ]),
          )
        : q.answerType == 'ranking'
            ? RankingInput(question: q, order: rankingOrder(q, answer), onChanged: (o) => _set(q.id, o))
            : TextFormField(
                key: ValueKey('${q.id}-$_generation'),
                initialValue: _empty(answer) ? '' : _show(answer),
                decoration: const InputDecoration(labelText: 'Number'),
                keyboardType: TextInputType.number,
                inputFormatters: digitColumnsFormatters(q),
                onChanged: (text) => _set(q.id, text),
              );
    return Container(
      key: ValueKey('key-${q.id}'),
      padding: EdgeInsets.fromLTRB(hard == null ? 20 : 17, 3, 20, 3),
      decoration: BoxDecoration(
        color: hard == null ? null : p.note,
        border: Border(
          top: rule,
          left: hard == null ? BorderSide.none : BorderSide(color: p.needsYou, width: 3),
          bottom: last ? rule : BorderSide.none,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 6,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 38),
                child: Text('Q${_number(q)}', softWrap: false, style: sheetText(15, weight: FontWeight.w800, color: p.ink)),
              ),
              if (inline) ...[
                input,
                if (note != null) Expanded(child: note),
              ] else
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Align(alignment: AlignmentDirectional.centerStart, child: input),
                    ?note,
                  ]),
                ),
            ],
          ),
          if (_toFix.contains(q.id))
            Padding(
              padding: const EdgeInsets.only(left: 44, bottom: 4),
              child: Row(
                spacing: 8,
                children: [
                  const Highlight(child: Text('? tap to fix')),
                  if (!_empty(answer))
                    TextButton(
                      onPressed: () => setState(() => _toFix.remove(q.id)),
                      child: Text('Keep ${_show(answer)}'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Answers set, Letter spread and Re-scores, side by side.
class _Strip extends StatelessWidget {
  const _Strip({required this.answersSet, required this.spread, required this.rescores});

  final String answersSet, spread;
  final int rescores;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final big = sheetText(22, weight: FontWeight.w800, color: p.ink);
    Widget cell(String label, Widget value, {double left = 10}) => Expanded(
          child: MergeSemantics(
            child: Padding(
              padding: EdgeInsets.fromLTRB(left, 11, 4, 11),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 1, children: [
                FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(label, style: sheetText(12, color: p.muted))),
                value,
              ]),
            ),
          ),
        );
    final line = VerticalDivider(width: 1, thickness: 1, color: p.hairline);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: p.outline))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          cell('Answers set',
              FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(answersSet, style: big)),
              left: 0),
          line,
          cell('Letter spread',
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(spread, style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
              )),
          line,
          cell('Re-scores', Text('$rescores', style: big)),
        ]),
      ),
    );
  }
}

/// One choice of a key row: 44 dp drawn, 48 dp to tap. Selected is ink.
class _LetterPill extends StatelessWidget {
  const _LetterPill({required this.label, required this.selected, required this.radio, required this.onTap});

  final String label;
  final bool selected, radio;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      checked: selected,
      inMutuallyExclusiveGroup: radio,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? p.ink : p.paper,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: selected ? p.ink : p.outline),
              ),
              child: Text(label,
                  key: const ValueKey('pill'),
                  style: sheetText(16, weight: selected ? FontWeight.w800 : FontWeight.w700, color: selected ? p.paper : p.muted)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Takes one photo of the filled answer sheet and returns what the engine read.
class _KeyCaptureScreen extends ConsumerStatefulWidget {
  const _KeyCaptureScreen({required this.template});
  final Template template;

  @override
  ConsumerState<_KeyCaptureScreen> createState() => _KeyCaptureScreenState();
}

class _KeyCaptureScreenState extends ConsumerState<_KeyCaptureScreen> {
  late final Future<CaptureSource> _source = ref.read(captureProvider)();
  var _busy = false;
  String? _banner;

  @override
  void dispose() {
    _source.then((s) => s.dispose(), onError: (_) {});
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // auto-capture once: a read key closes this screen, a refused photo re-arms the camera
    _source.then((s) => autoScan(s, active: () => mounted, busy: () => _busy, scan: _shoot), onError: (_) {});
  }

  /// Reads [photo] and returns the key to the key screen; false, with the reason on the banner, if refused.
  Future<bool> _shoot(Future<Uint8List> photo) async {
    setState(() {
      _busy = true;
      _banner = null;
    });
    try {
      final outcome = await ref.read(engineProvider).scan(await photo, {widget.template.id: widget.template});
      if (mounted) Navigator.pop(context, outcome);
      return true;
    } on QuizNotOnPhone {
      // only this quiz's template was given, so the markers name another quiz
      _banner = "This isn't this quiz's sheet. Scan the answer sheet printed for this quiz.";
    } on ScanFailure {
      // same wording as the scanner's "Can't read this sheet" card: the engine's own messages are for developers
      _banner = "Can't read this sheet. $cantReadText";
    } catch (_) {
      _banner = 'Could not read this photo. Retake it with the whole sheet in view.'; // never raw exception text
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: CameraPane(source: _source, onShutter: _shutter, busy: _busy, banner: _banner));

  /// The shutter disarms the gate for this sheet; a refused shot re-arms it, so the retake is automatic too.
  Future<void> _shutter() async {
    if (!await _shoot(_source.then((s) => s.takeNow()))) (await _source).rearm();
  }
}
