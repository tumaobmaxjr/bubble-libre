import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/grade.dart';
import '../data/quiz_data.dart';
import '../engine/capture.dart';
import '../engine/engine.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/answer_input.dart';
import '../widgets/bubble.dart';
import '../widgets/camera_pane.dart';
import '../widgets/highlight.dart';
import '../widgets/page.dart';

const _recordOnly = {'matrix', 'ordinal_scale'}; // recorded, not scored (spec)

bool _scored(Question q) => q.answerType != 'code' && !_recordOnly.contains(q.answerType);

bool _empty(Object? a) => a == null || a == '' || (a is List && (a.isEmpty || a.contains(null))); // null: an unplaced rank

String _show(Object? a) => a is List ? a.join(', ') : '$a';

/// How the screen opens when the quiz has no key yet.
enum KeyStart { choose, typeIn, scan }

/// Step 4: the answer key, scanned from a filled sheet or typed in. Nothing is saved until every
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
      load: (db) async => (await db.getQuiz(widget.quizId))!,
      builder: (context, Quiz quiz) {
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
        return TitledPage(
          title: 'Answer key',
          subtitle: _toFix.isEmpty ? quiz.name : '${_toFix.length} to fix',
          actions: [
            IconButton(
                tooltip: 'Scan again', icon: const Icon(Icons.document_scanner_outlined), onPressed: () => _scan(t))
          ],
          body: ListView.builder(
            itemCount: questions.length,
            itemBuilder: (context, i) => _row(questions[i], answers[questions[i].id], band: i.isOdd),
          ),
          bottom: FilledButton.icon(
              onPressed: _toFix.isEmpty ? () => _save(quiz, t) : null,
              icon: const Icon(Icons.key_outlined),
              label: const Text('Save key')),
        );
      },
    );
  }

  Widget _row(Question q, Object? answer, {required bool band}) {
    final multi = q.answerType == 'multi_select';
    final bubbles = q.answerType != 'numerical' && q.answerType != 'ranking';
    return Container(
      key: ValueKey('key-${q.id}'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 4),
      decoration: band ? BoxDecoration(color: context.palette.band) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 36,
                child: Text(q.label.replaceAll('.', ''), style: sheetText(15, weight: FontWeight.w700)),
              ),
              Expanded(
                child: bubbles
                    ? Wrap(
                        children: [
                          for (final label in q.colLabels)
                            Bubble(
                              label: label,
                              state: (answer is List ? answer.contains(label) : answer == label)
                                  ? BubbleState.filled
                                  : BubbleState.empty,
                              onTap: () {
                                if (!multi) return _set(q.id, label);
                                final l = [...(_answers![q.id] as List? ?? const [])]; // now, not as built: taps can come between builds
                                l.contains(label) ? l.remove(label) : l.add(label);
                                _set(q.id, l..sort());
                              },
                            ),
                        ],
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
                          ),
              ),
            ],
          ),
          if (_toFix.contains(q.id))
            Padding(
              padding: const EdgeInsets.only(left: 36, bottom: 4),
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
      final outcome = await ref.read(engineProvider).scan(await photo, widget.template);
      if (mounted) Navigator.pop(context, outcome);
      return true;
    } on ScanFailure catch (e) {
      _banner = e.message;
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
