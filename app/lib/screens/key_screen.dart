import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_state.dart';
import '../data/db.dart';
import '../data/grade.dart';
import '../data/quiz_data.dart';
import '../data/stats.dart';
import '../engine/capture.dart';
import '../engine/engine.dart';
import '../widgets/quiz_form.dart' show multiUpIdsOf;
import '../sheet/answer_key_pdf.dart';
import '../sheet/template.dart';
import '../theme.dart';
import '../widgets/answer_input.dart';
import '../widgets/camera_pane.dart';
import '../widgets/highlight.dart';
import '../widgets/item_scoring_sheet.dart';
import '../widgets/save_changes_sheet.dart';
import '../widgets/set_tabs.dart';
import '../widgets/leave_guard.dart';
import '../widgets/page.dart';
import '../widgets/scan_cards.dart' show refusalCopy;
import 'item_analysis_screen.dart';
import 'quiz_screen.dart' show printQuiz;
import 'scan_screen.dart';
import '../widgets/board_icons.dart';

const _recordOnly = {'matrix', 'ordinal_scale'}; // recorded, not scored (spec)

bool _scored(Question q) => q.answerType != 'code' && !_recordOnly.contains(q.answerType);

bool _empty(Object? a) => a == null || a == '' || (a is List && (a.isEmpty || a.contains(null))); // null: an unplaced rank

/// Nothing picked at all: no answer, which everyone gets the point for. A ranking with some items placed is not blank
/// but unfinished, so it is still to fix.
bool _blank(Object? a) => a == null || a == '' || (a is List && a.every((x) => x == null));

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
  const KeyScreen({super.key, required this.quizId, this.start = KeyStart.choose, this.thenPrint = false, this.scanned, this.set = 'A'});

  final int quizId;
  final KeyStart start;

  /// From New quiz: nothing is printed yet, and saving the key prints the sheets.
  final bool thenPrint;

  /// A key sheet the regular scanner read: its letters fill the screen, to check and save.
  final ScanOutcome? scanned;

  /// The set shown first, and the one [scanned] is for.
  final String set;

  @override
  ConsumerState<KeyScreen> createState() => _KeyScreenState();
}

/// One set's key as it is on screen; a quiz with one set has one.
class _Draft {
  Map<String, Object?>? answers; // null until scanned, typed or loaded; a choose-one item's key letter, not its extras
  final own = <String, Map<String, dynamic>>{}; // what an item sets apart from its section: points, scoring
  final toFix = <String>{};

  /// Something is picked: a set only looked at is not a key.
  bool get begun => answers?.values.any((a) => !_blank(a)) ?? false;

  String? saved; // as last loaded or saved, null for a set with no key

  /// Order and empty entries don't count: an item's points set and put back is no change.
  String get _now => jsonEncode([answers, {for (final e in own.entries) if (e.value.isNotEmpty) e.key: SplayTreeMap<String, dynamic>.of(e.value)}]);

  void markSaved() => saved = _now;

  /// Leaving now loses something.
  bool get changed => saved == null ? begun : _now != saved;

  bool get complete => answers != null && !answers!.values.any(_blank);
}

class _KeyScreenState extends ConsumerState<KeyScreen> {
  final _drafts = {for (final l in AppDb.setLetters) l: _Draft()};
  late var _letter = widget.set; // the tab
  _Draft get _draft => _drafts[_letter]!;
  Map<String, Object?>? get _answers => _draft.answers;
  Map<String, Map<String, dynamic>> get _own => _draft.own;
  Set<String> get _toFix => _draft.toFix;
  var _generation = 0; // new text fields after each scan or Type it in
  var _started = false;

  void _loadSaved(_Draft d, String keyJson, Template t) {
    final saved = (jsonDecode(keyJson) as Map<String, dynamic>)['questions'] as Map<String, dynamic>;
    d.answers = {};
    for (final q in t.questions.where(_scored)) {
      final item = saved[q.id] as Map? ?? const {};
      d.answers![q.id] = _savedAnswer(q, item);
      d.own[q.id] = {
        if (item['points'] != null) 'points': item['points'],
        if (q.answerType == 'multi_select' && item['scoring'] != null && item['scoring'] != 'everyone') 'scoring': item['scoring'],
      };
    }
    d.markSaved();
  }

  /// A choose-one item: several picked letters mean any of them is right.
  static bool _oneLetter(Question q) => q.answerType == 'options';

  /// Picked letters as the screen keeps them: null for none, the letter for one, a sorted list for several.
  static Object? _picked(Iterable<Object?> letters) {
    final l = [for (final x in letters) '$x']..sort();
    return l.isEmpty ? null : (l.length == 1 ? l.single : l);
  }

  static Object? _savedAnswer(Question q, Map? item) {
    final a = item?['answer'];
    return _oneLetter(q) && a is List ? _picked(a) : a;
  }

  /// The item as the key stores it. No answer: everyone gets the point. Points and rule only when they differ
  /// from the section.
  Map<String, dynamic> _item(_Draft d, Question q) {
    final a = d.answers![q.id], own = d.own[q.id] ?? const {};
    if (_blank(a)) return {'scoring': 'everyone', if (own['points'] != null) 'points': own['points']};
    return {
      'answer': a,
      if (_oneLetter(q) && a is List) 'scoring': 'any_of',
      ...own,
      if (own['scoring'] == 'partial_letters') 'options': q.colLabels.length,
    };
  }

  /// The item's section: its points and, for select-all, its way to score.
  ({double points, String scoring}) _section(Quiz quiz, Question q) {
    final spec = specOf(quiz);
    final i = spec == null ? null : sectionOfQuestion(spec, q.id);
    final sec = i == null ? null : (spec!['sections'] as List)[i] as Map;
    return (
      points: (sec?['points'] as num?)?.toDouble() ?? 1,
      scoring: q.answerType == 'multi_select' ? (sec?['scoring'] as String? ?? 'exact') : 'exact',
    );
  }

  double _points(Quiz quiz, Question q) => (_own[q.id]?['points'] as num?)?.toDouble() ?? _section(quiz, q).points;

  void _setPoints(Quiz quiz, Question q, double p) => setState(() {
        final own = _own[q.id] ??= {};
        p == _section(quiz, q).points ? own.remove('points') : own['points'] = pointsValue(p);
      });

  Future<void> _openHowToScore(Quiz quiz, Question q) async {
    final sec = _section(quiz, q).scoring;
    final r = await showHowToScoreSheet(context, title: 'Question ${_number(q)}', current: _own[q.id]?['scoring'] as String? ?? sec, section: sec);
    if (r == null || !mounted) return;
    setState(() {
      final own = _own[q.id] ??= {};
      r == sec ? own.remove('scoring') : own['scoring'] = r;
    });
  }

  /// A select-all item scored apart from its section: "Partial", or "All or nothing" over a partial section.
  String? _ruleTag(Quiz quiz, Question q) {
    final rule = _own[q.id]?['scoring'];
    if (rule == null || rule == _section(quiz, q).scoring) return null;
    return rule == 'exact' ? 'All or nothing' : 'Partial';
  }

  void _beginTyping(Template t) {
    _generation++;
    _draft.answers = {for (final q in t.questions.where(_scored)) q.id: null};
    _toFix.clear();
  }

  void _typeIn(Template t) => setState(() => _beginTyping(t));

  /// The camera, for the key sheet of any set. With sets it stays open until each one without a key is read.
  /// [explain]: it opened by itself, from New quiz, so it says what to scan.
  Future<void> _scan(QuizKeys keys, Template t, {bool explain = false}) async {
    final db = ref.read(dbProvider);
    final sheets = await sheetsOf(db, keys.quiz);
    if (!mounted) return;
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) => _KeyCaptureScreen(
                sheets: sheets,
                needed: _needsKey(keys),
                explain: explain,
                onRead: (outcome, letter) => setState(() {
                      _letter = letter;
                      _fill(outcome, t);
                    }))));
  }

  /// The sets with no key saved, nor every answer picked here: one letter tapped is not a key yet.
  Set<String> _needsKey(QuizKeys keys) => {for (final l in keys.letters) if (keys.jsonOf(l) == null && !_drafts[l]!.complete) l};

  /// Goes to a set's tab. The number fields are made again: they keep their own text, which is the other set's.
  void _openTab(String letter) => setState(() {
        _letter = letter;
        _generation++;
      });

  void _fill(ScanOutcome outcome, Template t) {
    final (:key, :toFix) = keyFromScan(outcome, t);
    final questions = key['questions'] as Map<String, dynamic>;
    _generation++;
    _draft.answers = {for (final q in t.questions.where(_scored)) q.id: (questions[q.id] as Map?)?['answer']};
    _toFix
      ..clear()
      ..addAll([for (final q in toFix) if (!_blank(_answers![q])) q]); // a blank one is "no answer", not a mark to check
  }

  /// Scan key sheet: print one to shade, or scan the one already shaded.
  Future<void> _scanOrPrint(QuizKeys keys, Template t) async {
    final many = keys.sets.isNotEmpty;
    final scan = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final p = context.palette;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
            Text('Scan a key sheet', style: sheetText(18, weight: FontWeight.w800, color: p.ink)),
            Text('Print it, shade the right answers, then scan it.${many ? ' One for each set, in any order.' : ''} A normal answer sheet of this quiz works too.', style: sheetText(14, color: p.muted).copyWith(height: 1.4)),
            const SizedBox(height: 2),
            OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 54)),
                onPressed: () => Navigator.pop(context, false),
                icon: BoardIcons.printer(size: 20),
                label: Text(many ? 'Print key sheets' : 'Print key sheet')),
            FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
                onPressed: () => Navigator.pop(context, true),
                icon: BoardIcons.scan(),
                label: const Text('Scan key sheet')),
          ]),
        );
      },
    );
    if (scan == null || !mounted) return;
    if (scan) return _scan(keys, t);
    await printQuiz(ref, ScaffoldMessenger.of(context), keys.quiz, navigator: Navigator.of(context), keySheet: true);
  }

  void _set(String qid, Object? answer) => setState(() {
        _answers![qid] = answer;
        // seen: a blank one is "no answer", which everyone gets the point for; a half-placed ranking is still to fix
        _empty(answer) && !_blank(answer) ? _toFix.add(qid) : _toFix.remove(qid);
      });

  /// "Q7 B → C" for one changed answer, "3 answers changed" for more; null when nothing changed from the saved key.
  String? _changes(_Draft d, String? keyJson, Template t) {
    final saved = keyJson == null ? null : (jsonDecode(keyJson) as Map<String, dynamic>)['questions'] as Map<String, dynamic>;
    String canon(Object? item) => jsonEncode(SplayTreeMap<String, dynamic>.of(((item as Map?) ?? const {}).cast<String, dynamic>()));
    final changed = [
      for (final q in t.questions.where(_scored))
        if (saved == null || canon(saved[q.id]) != canon(_item(d, q))) q
    ];
    if (changed.isEmpty) return null;
    if (saved == null || changed.length > 1) return saved == null ? 'Answer key set' : '${changed.length} answers changed';
    final q = changed.single, was = _savedAnswer(q, saved[q.id] as Map?);
    if (jsonEncode(was) == jsonEncode(d.answers![q.id])) return 'Q${_number(q)} scoring changed';
    return 'Q${_number(q)} ${_empty(was) ? '—' : _show(was)} → ${_show(d.answers![q.id])}';
  }

  var _saving = false; // a double tap must not save, print or go back twice

  Future<void> _save(QuizKeys keys, Template t, List<SheetView> sheets) async {
    if (_saving) return;
    _saving = true;
    try {
      await _saveKey(keys, t, sheets);
    } finally {
      _saving = false;
    }
  }

  /// "Q1 and Q5 have no answer…": asked before a key with blank items is saved. True to save. [blank] holds each set's
  /// items; with [many] sets the question says whose they are.
  Future<bool> _confirmNoAnswer(Map<String, List<String>> blank, {required bool many}) async {
    final items = [for (final MapEntry(:key, :value) in blank.entries) for (final q in value) many ? 'Set $key $q' : q];
    final counts = many
        ? joinNames([for (final MapEntry(:key, :value) in blank.entries) 'Set $key has ${plural(value.length, 'question')} with no answer'])
        : '${items.length} questions have no answer';
    return
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(items.length > 5
              ? '$counts. Everyone gets the point for them.'
              : '${joinNames(items)} ${items.length == 1 ? 'has' : 'have'} no answer. Everyone gets the point for ${items.length == 1 ? 'it' : 'them'}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Go back')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ) ??
      false;
  }

  Future<void> _saveKey(QuizKeys keys, Template t, List<SheetView> sheets) async {
    final quiz = keys.quiz, many = keys.sets.isNotEmpty;
    String of(String letter, String s) => many ? 'Set $letter: $s' : s;
    // every tab is saved; a set nobody began still needs its key
    final letters = [for (final l in keys.letters) if (_drafts[l]!.answers != null && (!many || _drafts[l]!.begun || keys.jsonOf(l) != null)) l];
    if (letters.isEmpty && !widget.thenPrint) letters.add(_letter); // nothing picked at all: ask about this tab, as with one set
    // an unclear mark on another tab: go there, as Save is off while this one has some
    if (letters.where((l) => _drafts[l]!.toFix.isNotEmpty).firstOrNull case final l?) return _openTab(l);
    final blank = {
      for (final l in letters)
        if (!_drafts[l]!.complete) l: [for (final q in t.questions.where(_scored)) if (_blank(_drafts[l]!.answers![q.id])) 'Q${_number(q)}']
    };
    if (blank.isNotEmpty && !await _confirmNoAnswer(blank, many: many)) return;
    if (!mounted) return;
    // A key that changes what scanned sheets scored says so first, as Edit quiz does. With no sheets there is nothing to re-score.
    final rescored = [
      for (final l in letters)
        if (_ofSet(sheets, l).length case final n when n > 0)
          if (_changes(_drafts[l]!, keys.jsonOf(l), t) case final change?) (title: of(l, change), n: n)
    ];
    if (rescored.isNotEmpty &&
        !await showSaveChangesSheet(context,
            quizName: quiz.name,
            sheets: rescored.fold(0, (a, r) => a + r.n),
            rows: [
              for (final (:title, :n) in rescored)
                (
                  title: title,
                  note: 'This re-scores ${plural(n, 'sheet')} and changes ${n == 1 ? 'its summary' : 'their summaries'}.',
                  warn: false,
                  icon: BoardIcons.key,
                )
            ],
            action: 'Save and re-score')) {
      return;
    }
    final db = ref.read(dbProvider);
    await db.transaction(() async {
      for (final l in letters) {
        await db.setSetKey(
            quiz.id,
            l,
            jsonEncode({
              'template_id': quiz.id,
              'questions': {
                for (final q in t.questions)
                  if (_scored(q))
                    q.id: _item(_drafts[l]!, q)
                  else if (_recordOnly.contains(q.answerType))
                    q.id: {'scoring': 'record_only'},
              },
            }));
      }
    });
    for (final l in letters) {
      _drafts[l]!.markSaved();
    }
    if (!mounted) return;
    if (!widget.thenPrint) {
      if (Navigator.canPop(context)) Navigator.pop(context);
      return;
    }
    // the key is saved first: a cancelled or failed print keeps it, and the quiz prints later
    await printQuiz(ref, ScaffoldMessenger.of(context), quiz, navigator: Navigator.of(context));
    if (mounted && ModalRoute.of(context)!.isCurrent) Navigator.pop(context); // unless the teacher went back meanwhile
  }

  static List<SheetView> _ofSet(List<SheetView> sheets, String letter) => [for (final s in sheets) if ((s.row.setLetter ?? 'A') == letter) s];

  var _printing = false; // a double tap must not open the print menu twice

  /// A one-page PDF of the key on screen, opened in the system print dialog.
  Future<void> _print(QuizKeys keys, Template t, List<Question> questions, Map<String, Object?> answers) async {
    final quiz = keys.quiz, keyJson = keys.jsonOf(_letter);
    final name = keys.sets.isEmpty ? quiz.name : '${quiz.name} Set $_letter';
    if (_printing) return;
    // Only the saved key is printed: letters changed, scanned or left to fix on screen are not the key yet.
    if (_toFix.isNotEmpty || _changes(_draft, keyJson, t) != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Save the key first, then print it.')));
      return;
    }
    _printing = true;
    final messenger = ScaffoldMessenger.of(context);
    final db = ref.read(dbProvider);
    final region = defaultPaper(View.of(context).platformDispatcher.locale);
    var failure = 'Could not make the PDF. Try again.';
    try {
      final paper = await db.getPref('paper') ?? region;
      final classes = [for (final id in await db.classesOf(quiz.id)) (await db.getClassList(id)).name];
      final pdf = await answerKeyPdf(
        quiz: name,
        classes: classes.join(', '),
        day: quizDay(quiz) ?? DateTime.now(),
        spread: _spread(questions, answers),
        // the saved key's words: "A or C" where either is right, "A, C" where both are
        lines: [for (final q in questions) (number: _number(q), answer: _empty(answers[q.id]) ? '—' : keyAnswer(keyJson, q.id))],
        paper: paper,
      );
      failure = 'Could not open printing. Try again.';
      await ref.read(printPdfProvider)(pdf, '$name answer key'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-'));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    } finally {
      _printing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LeaveGuard(
      changed: () => _drafts.values.any((d) => d.changed),
      lost: 'Your answers will be lost.',
      child: Live(
      load: (db) async {
        final quiz = (await db.getQuiz(widget.quizId))!;
        return (await keysOf(db, quiz), await sheetViews(db, quiz));
      },
      builder: (context, (QuizKeys, List<SheetView>) data) {
        final (keys, allSheets) = data;
        final quiz = keys.quiz, t = templateOf(quiz);
        if (!keys.letters.contains(_letter)) {
          _letter = 'A'; // its set was removed meanwhile
          _generation++;
        }
        for (final l in keys.letters) {
          if (keys.jsonOf(l) case final saved? when _drafts[l]!.answers == null) _loadSaved(_drafts[l]!, saved, t);
        }
        final sheets = _ofSet(allSheets, _letter), keyJson = keys.jsonOf(_letter);
        if (widget.scanned case final scanned? when !_started) {
          _started = true;
          _fill(scanned, t); // over the saved key, whose points and ways to score stay
        }
        if (_answers == null && !_started) {
          _started = true;
          if (widget.start == KeyStart.typeIn) _beginTyping(t);
          if (widget.start == KeyStart.scan) WidgetsBinding.instance.addPostFrameCallback((_) => _scan(keys, t, explain: true));
        }
        if (_answers == null && widget.start == KeyStart.typeIn) _beginTyping(t); // the next tab, when typing them in
        final needsKey = _needsKey(keys);
        final tabs = keys.sets.isEmpty
            ? null
            : SetTabs(
                letters: keys.letters,
                selected: _letter,
                needsKey: needsKey,
                onChanged: _openTab);
        final answers = _answers;
        final canScan = ScanScreen.open == 0; // as Rescan: two never open the camera
        if (answers == null) {
          return TitledPage(
            title: 'Answer key',
            subtitle: quiz.name,
            subtitleWidget: tabs == null ? null : const _NeedsKeyLine(),
            body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (tabs != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: tabs),
              Expanded(
                child: EmptyNote(canScan
                    ? 'Scan a key sheet with the right answers shaded, or type the answers in.'
                    : 'Type the answers in. To scan them from a sheet, close the scanner first.'),
              ),
            ]),
            bottom: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (canScan) FilledButton.icon(
                    onPressed: () => _scanOrPrint(keys, t),
                    icon: BoardIcons.scan(),
                    label: const Text('Scan key sheet')),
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
        final blank = questions.where((q) => _blank(answers[q.id])).length;
        final classes = {for (final s in sheets) s.row.classListId}.length;
        final rows = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              const Eyebrow('Answer key', padding: EdgeInsets.zero),
              Text(quiz.name,
                  style: pageTitle(p.ink)),
              if (tabs != null && needsKey.isNotEmpty)
                const _NeedsKeyLine()
              else if (widget.thenPrint)
                Text('Set the key, then print the sheets.', style: sheetText(14, color: p.muted)),
              if (_toFix.isNotEmpty || blank > 0)
                Text([if (_toFix.isNotEmpty) '${_toFix.length} to fix', if (blank > 0) '$blank with no answer'].join(' · '),
                    style: sheetText(13, color: p.muted)),
            ]),
          ),
          if (tabs != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: tabs),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _Strip(answersSet: '$set / ${questions.length}', spread: _spread(questions, answers), rescores: sheets.isEmpty ? null : sheets.length),
          ),
          if (sheets.isNotEmpty)
            NoteBox(
              'Changing a letter re-scores the ${plural(sheets.length, tabs == null ? 'sheet' : 'Set $_letter sheet')} already scanned.'
              '${hard.isEmpty ? '' : ' Yellow rows were missed most by ${classes == 1 ? 'this class' : 'these classes'}.'}',
              margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Tap the correct letter', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
              Text('All ${questions.length} questions', style: sheetText(12, color: p.muted)),
            ]),
          ),
        ];
        return Scaffold(
          appBar: AppBar(actions: [
            // only a saved key can be printed
            if (keyJson != null)
              IconButton(
                tooltip: 'Print answer key',
                icon: BoardIcons.printer(size: 18),
                style: IconButton.styleFrom(side: BorderSide(color: p.outline), minimumSize: const Size(44, 44), tapTargetSize: MaterialTapTargetSize.padded),
                onPressed: () => _print(keys, t, questions, answers),
              ),
            const SizedBox(width: 8),
            if (finished.isNotEmpty)
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44), tapTargetSize: MaterialTapTargetSize.padded, textStyle: sheetText(15, weight: FontWeight.w700)),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ItemAnalysisScreen(quizId: quiz.id, classListId: (latestSheet(finished) ?? finished.first.row).classListId, set: tabs == null ? null : _letter))),
                child: const Text('Item analysis'),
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
                    return _row(quiz, q, answers[q.id], hard: hard[q.id], last: q == questions.last);
                  },
                ),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
                child: Row(spacing: 10, children: [
                  // from New quiz nothing is printed yet, so there is no key sheet to scan
                  if (!widget.thenPrint && canScan)
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 56)),
                        onPressed: () => _scanOrPrint(keys, t),
                        child: const Text('Scan key sheet'),
                      ),
                    ),
                  Expanded(
                    child: widget.thenPrint
                        ? FilledButton.icon(
                            onPressed: _toFix.isEmpty ? () => _save(keys, t, allSheets) : null,
                            icon: BoardIcons.printer(size: 20),
                            label: const Text('Save and print', textAlign: TextAlign.center),
                          )
                        : FilledButton(
                            onPressed: _toFix.isEmpty ? () => _save(keys, t, allSheets) : null,
                            child: const Text('Save key'),
                          ),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
      ),
    );
  }

  Widget _row(Quiz quiz, Question q, Object? answer, {ItemStat? hard, required bool last}) {
    final p = context.palette;
    final multi = q.answerType == 'multi_select';
    final letters = _letters(q);
    // five letters and their points just fit the line of a 360 dp phone, with no gaps between them
    final five = letters && q.colLabels.length > 4;
    // five pills leave no room for "9 of 32" on a phone, and four none for a select-all's ⋯ button on a narrow one
    final inline = letters &&
        !five &&
        MediaQuery.textScalerOf(context).scale(32) + 6 + q.colLabels.length * 50 + 6 + MediaQuery.textScalerOf(context).scale(_PointsChip.width) <=
            MediaQuery.sizeOf(context).width - 40;
    final rule = BorderSide(color: p.hairline);
    final note = hard == null
        ? null
        : Text('${hard.right} of ${hard.counted}\nright',
            textAlign: TextAlign.right, style: sheetText(11, weight: FontWeight.w700, color: p.muted));
    final input = letters
        ? Semantics(
            container: true,
            label: 'Correct answer for question ${_number(q)}${hard == null ? '' : ', one of the most missed questions'}',
            child: Wrap(spacing: five ? 0 : 2, runSpacing: 2, children: [
              for (final label in q.colLabels)
                _LetterPill(
                  label: label,
                  selected: answer is List ? answer.contains(label) : answer == label,
                  radio: !multi,
                  onTap: () {
                    // now, not as built: taps can come between builds. A tap on a picked letter drops it.
                    final now = _answers![q.id];
                    if (!multi && !_oneLetter(q)) return _set(q.id, now == label ? null : label);
                    final l = {...(now is List ? now : [?now])};
                    l.contains(label) ? l.remove(label) : l.add(label);
                    _set(q.id, multi ? ([for (final x in l) '$x']..sort()) : _picked(l));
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
    final ruleTag = multi ? _ruleTag(quiz, q) : null;
    final chip = _PointsChip(
      key: ValueKey('points-${q.id}'),
      question: _number(q),
      points: _points(quiz, q),
      own: _own[q.id]?['points'] != null,
      fixedWidth: letters && !inline,
      onChanged: (v) => _setPoints(quiz, q, v),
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
            spacing: five ? 0 : 6,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 32),
                child: Text('Q${_number(q)}', softWrap: false, style: sheetText(15, weight: FontWeight.w800, color: p.ink)),
              ),
              if (inline) ...[
                input,
                Expanded(child: note ?? const SizedBox.shrink()),
                chip,
              ] else if (letters)
                Expanded(
                  child: _LastAtEnd(children: [
                    input,
                    Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [?note, chip]),
                  ]),
                )
              else
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Align(alignment: AlignmentDirectional.centerStart, child: input),
                    Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [?note, chip]),
                  ]),
                ),
            ],
          ),
          if (multi)
            Padding(
              padding: const EdgeInsets.only(left: 30),
              // how this select-all item scores, always in view; filled when it differs from its section
              child: Tooltip(
                message: 'How to score question ${_number(q)}',
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => _openHowToScore(quiz, q),
                  child: SizedBox(
                    height: 48,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: 1,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                        decoration: ShapeDecoration(
                          color: ruleTag == null ? null : p.soft,
                          shape: StadiumBorder(side: BorderSide(color: ruleTag == null ? p.outline : p.ink)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
                          Text(selectAllRules[_own[q.id]?['scoring'] ?? _section(quiz, q).scoring]!,
                              style: sheetText(13, weight: FontWeight.w700, color: ruleTag == null ? p.muted : p.ink)),
                          Icon(Icons.arrow_drop_down, size: 20, color: p.muted),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (_blank(answer) && !_toFix.contains(q.id))
            const Padding(
              padding: EdgeInsets.only(left: 44, bottom: 6),
              child: Highlight(child: Text('No answer · everyone gets the point')),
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
  const _Strip({required this.answersSet, required this.spread, this.rescores});

  final String answersSet, spread;
  final int? rescores; // null: no sheets scanned, nothing to re-score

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
          if (rescores != null) ...[
            line,
            cell('Re-scores', Text('$rescores', style: big)),
          ],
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
        customBorder: const CircleBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            // a bubble, as on the printed sheet; it grows with large text so the letter is never clipped
            child: Container(
              constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: selected ? p.ink : p.paper,
                shape: BoxShape.circle,
                border: Border.all(color: selected ? p.ink : p.outline, width: 1.5),
              ),
              // not the Container's alignment: that fills a Wrap's whole width, one letter a line
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(label,
                    key: const ValueKey('pill'),
                    style: sheetText(16, weight: selected ? FontWeight.w800 : FontWeight.w700, color: selected ? p.paper : p.muted)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A [Wrap] with its last child at the right edge: beside the others when it fits, else under them.
class _LastAtEnd extends Wrap {
  const _LastAtEnd({required super.children}) : super(crossAxisAlignment: WrapCrossAlignment.center);

  @override
  RenderWrap createRenderObject(BuildContext context) =>
      _RenderLastAtEnd(crossAxisAlignment: crossAxisAlignment, textDirection: Directionality.of(context));
}

class _RenderLastAtEnd extends RenderWrap {
  _RenderLastAtEnd({required super.crossAxisAlignment, required super.textDirection});

  @override
  void performLayout() {
    super.performLayout();
    final last = lastChild!, data = last.parentData! as WrapParentData;
    data.offset = Offset(size.width - last.size.width, data.offset.dy);
  }
}

/// "1 pt" beside a row: a tap opens − points + in a small menu. Filled when the item has points of its own.
class _PointsChip extends StatelessWidget {
  const _PointsChip({super.key, required this.question, required this.points, required this.own, required this.fixedWidth, required this.onChanged});

  /// About the width it takes, before text scaling: what the row keeps free for it.
  static const width = 70.0;

  final String question;
  final double points;
  final bool own;

  /// One width for all points. Else "1.5 pt" could move under the letters, and the open menu with it, between two taps on +.
  final bool fixedWidth;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = '${pointsText(points)} pt';
    return MenuAnchor(
      alignmentOffset: const Offset(-60, 0),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: PointsStepper(points: points, what: ' for question $question', onChanged: onChanged),
        ),
      ],
      builder: (context, menu, _) => Semantics(
        button: true,
        label: 'Points for question $question: ${pointsText(points)}',
        excludeSemantics: true,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: SizedBox(
            height: 48,
            child: Center(
              child: Container(
                width: fixedWidth ? MediaQuery.textScalerOf(context).scale(13) / 13 * 48 : null,
                padding: EdgeInsets.symmetric(horizontal: fixedWidth ? 5 : 10, vertical: 6),
                decoration: ShapeDecoration(
                  color: own ? p.soft : null,
                  shape: StadiumBorder(side: BorderSide(color: own ? p.ink : p.outline)),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(text, softWrap: false, style: sheetText(13, weight: FontWeight.w700, color: own ? p.ink : p.muted)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Takes one photo of the filled answer sheet and returns what the engine read.
class _KeyCaptureScreen extends ConsumerStatefulWidget {
  const _KeyCaptureScreen({required this.sheets, required this.needed, required this.onRead, this.explain = false});

  /// The quiz's sheet, or each set's with its letter.
  final List<(Template, String?)> sheets;

  /// The sets with no key yet: the camera stays until they are read.
  final Set<String> needed;
  final void Function(ScanOutcome outcome, String letter) onRead;
  final bool explain;

  @override
  ConsumerState<_KeyCaptureScreen> createState() => _KeyCaptureScreenState();
}

class _KeyCaptureScreenState extends ConsumerState<_KeyCaptureScreen> {
  late Future<CaptureSource> _source;
  var _busy = false, _opened = false, _picking = false;
  Uint8List? _frozen; // the photo being read, shown over the camera
  var _frozenFit = BoxFit.cover;
  String? _banner;

  /// The card that says what to scan, until the first photo. The pane hides it while the camera is off, and it is back
  /// when Allow camera or Try again opens the camera.
  late var _explain = widget.explain;
  late final _left = {...widget.needed};
  String? _read; // the set read last, while others are left

  Map<int, Template> get _templates => {for (final (t, _) in widget.sheets) t.id: t};

  @override
  void dispose() {
    _source.then((s) => s.dispose(), onError: (_) {});
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _open();
  }

  /// Opens the camera, for the first time or again: the old one is closed and its scanning loop stops.
  void _open() {
    if (_opened) _source.then((s) => s.dispose(), onError: (_) {});
    _opened = true;
    final f = _source = ref.read(captureProvider)();
    // auto-capture once: a read key closes this screen, a refused photo re-arms the camera
    f.then((s) {
      s.multiUpIds = multiUpIdsOf(_templates.values);
      s.templates = _templates;
    }, onError: (_) {});
    f.then((s) => autoScan(s, active: () => mounted && identical(f, _source), busy: () => _busy || _picking, scan: _shoot), onError: (_) {}); // the pane shows why
  }

  /// Reads [photo] and gives the key to the key screen, then closes unless a set is left; false, with the reason on the banner, if refused.
  Future<bool> _shoot(Future<Uint8List> photo, {BoxFit fit = BoxFit.cover}) async {
    var read = false;
    setState(() {
      _busy = true;
      _banner = null;
      _explain = false;
    });
    try {
      final bytes = await photo;
      if (mounted) {
        setState(() {
          _frozen = bytes;
          _frozenFit = fit;
        });
      }
      final outcome = await ref.read(engineProvider).scan(bytes, _templates);
      if (!mounted) return true;
      final letter = widget.sheets.firstWhere((s) => s.$1.id == outcome.templateId).$2 ?? 'A';
      // the camera stays on between sets: a student's sheet that comes into view must not replace a key already there
      if (_left.isNotEmpty && !_left.contains(letter) && !outcome.keySheet) {
        _banner = 'Set $letter has its key already. Now scan Set ${_left.first}.';
        return true;
      }
      widget.onRead(outcome, letter);
      _left.remove(letter);
      if (_left.isEmpty) {
        read = true; // the frozen key stays on screen while the route closes
        if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context); // not when the teacher went back meanwhile
      } else {
        _read = letter;
      }
      return true;
    } on QuizNotOnPhone {
      // only this quiz's template was given, so the markers name another quiz
      _banner = "This isn't this quiz's sheet. Scan the key sheet or an answer sheet printed for this quiz.";
    } on UncutSheet catch (e) {
      _banner = '${e.message}. Show one sheet at a time.';
    } on ScanFailure catch (e) {
      // same wording as the scanner's card: the engine's own messages are for developers
      final (title, line) = refusalCopy(e.reason);
      _banner = '$title. $line';
    } catch (_) {
      _banner = 'Could not read this photo. Retake it with the whole sheet in view.'; // never raw exception text
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (!read) _frozen = null;
        });
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      body: CameraPane(
          source: _source,
          guide: widget.sheets.first.$1,
          onShutter: _shutter,
          onPickPhoto: _pickPhoto,
          frozen: _frozen,
          frozenFit: _frozenFit,
          onRetry: () => setState(_open),
          busy: _busy || _picking,
          banner: _banner,
          card: _explain
              ? const _ScanKeyCard()
              : _read != null && _left.isNotEmpty && _banner == null
                  ? _NextSetCard(read: _read!, left: _left)
                  : null));

  /// The shutter disarms the gate for this sheet; a refused shot re-arms it, so the retake is automatic too.
  Future<void> _shutter() async {
    if (!await _shoot(_source.then((s) => s.takeNow()))) (await _source).rearm();
  }

  /// Reads a key photo already on the phone, as if the shutter took it. While the picker is open the screen is busy,
  /// so the camera takes no key of its own.
  Future<void> _pickPhoto() async {
    setState(() {
      _picking = true;
      _banner = null;
    });
    Uint8List? photo;
    try {
      photo = await ref.read(pickPhotoProvider)();
    } catch (_) {
      _banner = pickFailed;
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // a key the camera read just before the tap has already closed this screen
    if (photo == null || !mounted || _busy || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await _shoot(Future.value(photo), fit: BoxFit.contain);
  }
}

/// On the key camera, in camera colours: the same in both themes.
class _ScanKeyCard extends StatelessWidget {
  const _ScanKeyCard();

  @override
  Widget build(BuildContext context) {
    final p = Palette.light;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
          child: BoardIcons.key(size: 22, color: p.ink),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Scan the key sheet', style: sheetText(17, weight: FontWeight.w800, color: p.ink)),
            Text('Fill in one printed sheet as the key, then scan it.', style: sheetText(14, color: p.muted).copyWith(height: 1.4)),
          ]),
        ),
      ]),
    );
  }
}

/// "Set A read. Now scan Set B": on the key camera while a set still needs its key. The teacher can go back at any time.
class _NextSetCard extends StatelessWidget {
  const _NextSetCard({required this.read, required this.left});
  final String read;
  final Set<String> left;

  @override
  Widget build(BuildContext context) {
    final p = Palette.light;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Set $read read', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
          Text('Now scan Set ${left.first}', style: sheetText(17, weight: FontWeight.w800, color: p.ink)),
          if (left.length > 1) Text('Any set, in any order.', style: sheetText(14, color: p.muted).copyWith(height: 1.4)),
        ]),
      ),
    );
  }
}

/// "* needs a key", for the tabs' asterisks.
class _NeedsKeyLine extends StatelessWidget {
  const _NeedsKeyLine();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '* ', style: sheetText(15, weight: FontWeight.w800, color: context.palette.red)),
          TextSpan(text: 'needs a key', style: sheetText(14, color: context.palette.muted)),
        ])),
      );
}
