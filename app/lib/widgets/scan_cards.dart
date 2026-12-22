import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/dates.dart';
import '../data/quiz_data.dart';
import '../engine/engine.dart' show ScanReason;
import '../engine/phone/read.dart' show isBlank;
import '../screens/scan_flow.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'class_dot.dart';
import 'pick_student_sheet.dart';
import 'retake_rule_sheet.dart';

const cantReadText =
    "Too blurry, or a corner of the sheet is hidden. Hold the phone steady and fit all four corners in the frame.";

/// The title and the one thing to do for a refused photo: the card, and the key camera's banner.
(String, String) refusalCopy(ScanReason reason) => switch (reason) {
  ScanReason.bent => ('Lay the sheet flat', 'Smooth it out and hold still.'),
  ScanReason.corners => ('Show all 4 corners', 'Keep fingers off the corners.'),
  ScanReason.unclear => ('Too much glare', 'Move away from the light.'),
  ScanReason.noSheet => ('Fit the whole sheet', 'Move back a little.'),
  ScanReason.twoSheets => ('One sheet at a time', 'Move the other sheets away.'),
  ScanReason.other => ("Can't read this sheet", cantReadText),
};

/// How many answers the scanner found, of how many.
(int, int) answersRead(SheetCard c) {
  final t = templateOf(c.quiz);
  final questions = t.questions.where((q) => q.answerType != 'code');
  return (questions.where((q) => !isBlank(c.sheet.responses[q.id])).length, questionCount(t));
}

/// The scanner's card for [card]. [onFix] opens the check screen for a sheet, [onKey] the answer key with a key sheet.
class ScanCardView extends StatelessWidget {
  const ScanCardView({super.key, required this.card, required this.flow, required this.db, required this.onFix, required this.onKey});

  final ScanCard card;
  final ScanFlow flow;
  final AppDb db;
  final void Function(SheetCard) onFix;
  final void Function(KeySheetRead) onKey;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: switch (card) {
        Saved c => _Shell(
          leading: _disc(p.ink, BoardIcons.check(size: 22, color: p.paper, stroke: 2.6)),
          title: c.sheet.name,
          // from Home nothing was selected, so the card says where: quiz, then the class with its dot
          lineWidget: flow.quizId == null
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 2), child: Text(c.quiz.name, style: sheetText(14, weight: FontWeight.w700, color: p.ink))),
                  _classLine(p, c.list, 13),
                  if (c.tryNo != null) Text('Saved as try ${c.tryNo}', style: sheetText(12, weight: FontWeight.w700, color: p.muted)),
                ])
              : null,
          line: flow.quizId == null ? null : '${c.sheet.studentId} · ${c.tryNo == null ? 'Saved' : 'Saved as try ${c.tryNo}'}',
          lineSize: 12,
          trailing: _answers(context, c),
        ),
        SavedNoKey c => _Shell(
          title: 'Saved to ${c.quiz.name}, no key yet',
          line: c.sheet.set == null ? 'Add the key to see scores.' : 'Add the key of Set ${c.sheet.set} to see scores.',
          place: _home(c),
          extra: flow.quizId == null ? [Text(c.sheet.name, style: sheetText(15, weight: FontWeight.w700, color: p.ink))] : const [],
          actions: [_Button('Scan next sheet', flow.setAside, filled: true)],
        ),
        CheckQuestion c => _Shell(
          leading: _disc(p.needsYou, BoardIcons.flag(size: 22, color: p.onNeedsYou)),
          // a faded print flags its blanks: say why, so the teacher can retake rather than check each one
          title: c.faded ? 'Faded print' : 'Check Q${c.label}',
          line: c.faded ? 'Retake in better light.' : '${c.sheet.name} · Tap to fix',
          place: _home(c),
          trailing: BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
          onTap: () => onFix(c),
        ),
        MovedQuiz c => _Shell(
          band: 'This sheet is from another quiz',
          title: 'Saved to ${c.quiz.name}${_noScore(c)}',
          titleSize: 21,
          line: c.from == null ? null : 'Not ${c.from!.name}. Nothing was added to it.',
          lineSize: 14,
          block: _movedBlock(p, c, c.unmatched ? 'Sheet not matched' : c.sheet.name, _classLine(p, c.list, 13), _answers(context, c, size: 20)),
        ),
        MovedClass c => _Shell(
          band: 'This student is in another class',
          title: 'Saved to ${c.list.name}${_noScore(c)}',
          titleDot: classColor(c.list),
          titleSize: 21,
          line: c.from == null ? null : 'Same quiz, not ${c.from!.name}.',
          lineSize: 14,
          block: _movedBlock(p, c, c.sheet.name, Text(c.quiz.name, style: sheetText(13, color: p.muted)), _answers(context, c, size: 20)),
        ),
        NoStudentId c => _Shell(
          leading: _disc(p.needsYou, BoardIcons.person(size: 22, color: p.onNeedsYou)),
          title: 'No student ID',
          line: 'Pick the student, or skip for now.',
          place: flow.quizId == null ? '${c.quiz.name} · ${c.list.name}' : 'Saved in ${c.list.name}',
          actions: [
            _Button('Leave unmatched', () => _answer(context, ScanAnswer.leaveUnmatched)),
            _Button('Pick student', () => _pick(context, c), filled: true),
          ],
        ),
        UnknownId c => _Shell(
          leading: _disc(p.needsYou, BoardIcons.people(size: 22, color: p.onNeedsYou)),
          title: 'Unknown ID ${c.sheet.studentId}',
          line: "This ID isn't on any class list. It may be miscopied.",
          place: flow.quizId == null ? '${c.quiz.name} · ${c.list.name}' : 'Saved in ${c.list.name}',
          // the board draws no X here, but this card has no Leave unmatched: without the X a miscopied ID blocks the camera
          onClose: flow.setAside,
          close: 'Close',
          actions: [
            _Button('Add to class', () => _add(context, c)),
            _Button('Pick student', () => _pick(context, c), filled: true),
          ],
        ),
        LeftUnmatched c => _Shell(
          title: 'Sheet not matched',
          line: 'Saved to ${c.list.name}, with no student.',
          place: _home(c),
          actions: [_Button('Scan next sheet', flow.setAside, filled: true)],
        ),
        AlreadyScanned c => _alreadyScanned(context, c),
        KeepWhich c => _Shell(
          onClose: c.sheetSaved ? flow.setAside : null,
          close: c.sheetSaved ? 'Close, the new sheet stays unmatched' : null,
          leading: _disc(const Color(0xFF23262A), BoardIcons.copy(size: 22, color: Colors.white)),
          title: '${c.firstName} has a typed result',
          line: '${c.firstName} has ${typedPhrase(c.quiz, c.typed)}.',
          place: flow.quizId == null || c.quiz.id != flow.quizId || c.list.id != flow.classId ? '${c.quiz.name} · ${c.list.name}' : null,
          actions: [
            _Button('Keep the scan', () => _answer(context, ScanAnswer.replace), filled: true),
            _Button(_keepTyped(c.typed), () => _answer(context, ScanAnswer.keepFirst)),
          ],
        ),
        WhichClass c => _Shell(
          onClose: flow.setAside,
          title: c.name != null
              ? 'Which class is ${c.name} in?'
              : c.readId == null
                  ? 'Which class is this sheet for?'
                  : 'Which class is ID ${c.readId} in?',
          line: c.readId == null
              ? '${c.quiz.name} is used by more than one class.'
              : 'This ID is on more than one class list for ${c.quiz.name}.',
          close: 'Set this sheet aside, nothing is saved',
          actions: [for (final k in c.options) _Button(_pickName(k, c.options), () => _answer(context, k), strong: true)],
          wide: switch (c.stackOf) {
            final s? => _Button('All of this stack is ${_pickName(s, c.options)}', () => _answer(context, AllOfStack(s)), filled: true),
            null => null,
          },
        ),
        AddClass c => _Shell(
          onClose: flow.setAside,
          title: c.options.length == 1
              ? "${c.options.single.$2.name}'s class isn't on this quiz"
              : "This student's class isn't on this quiz",
          line: c.options.length == 1
              ? "They are in ${c.options.single.$1.name}, which doesn't use ${c.quiz.name}."
              : "They are in ${joinNames([for (final (k, _) in c.options) k.name])}, which don't use ${c.quiz.name}.",
          close: 'Set this sheet aside, nothing is saved',
          actions: [
            _Button('Leave unmatched', () => _answer(context, ScanAnswer.leaveUnmatched), strong: true),
            for (final (k, _) in c.options) _Button('Add ${_pickName(k, [for (final (o, _) in c.options) o])} to quiz', () => _answer(context, k), filled: true),
          ],
        ),
        ClassToAdd c =>
          c.options.isEmpty
              ? _Shell(
                  title: 'Add a class first',
                  line: 'There are no classes on this phone yet. Add one under Classes, then scan this sheet again. Nothing was saved.',
                  actions: [_Button('Close', flow.setAside, filled: true)],
                )
              : _Shell(
                  onClose: flow.setAside,
                  title: 'Which class took this quiz?',
                  line: 'Pick one. It is added to ${c.quiz.name}, and this sheet is saved there.',
                  close: 'Set this sheet aside, nothing is saved',
                  actions: [for (final k in c.options) _Button(_pickName(k, c.options), () => _answer(context, k), strong: true)],
                ),
        Trouble c => _Shell(
          title: c.saved ? 'Sheet saved' : "Couldn't save this sheet",
          line: c.saved
              ? 'It was saved, but this card could not be shown. Find it in Results.'
              : 'Nothing was saved. Scan it again.',
          actions: [_Button('Scan next sheet', flow.setAside, filled: true)],
        ),
        CantRead c => _Shell(
          leading: _disc(p.needsYou, BoardIcons.warning(size: 22, color: p.onNeedsYou)),
          title: refusalCopy(c.reason).$1,
          line: refusalCopy(c.reason).$2,
          actions: [_Button('Retake', flow.setAside, filled: true)],
        ),
        CutFirst c => _Shell(
          leading: _disc(p.needsYou, BoardIcons.warning(size: 22, color: p.onNeedsYou)),
          title: c.title,
          line: 'One sheet at a time',
          actions: [_Button('Retake', flow.setAside, filled: true)],
        ),
        KeySheetRead c => _Shell(
          onClose: flow.setAside,
          close: 'Close, nothing is saved',
          leading: _disc(p.soft, BoardIcons.key(size: 22, color: p.ink)),
          title: 'This is a key sheet',
          line: "${c.quiz.name}${c.letter == null ? '' : ', Set ${c.letter}'}. It was not saved as a student's sheet.",
          actions: [_Button('Use it as the answer key', () => onKey(c), filled: true)],
        ),
        NotOnPhone() => _Shell(
          title: "This quiz isn't on this phone",
          line: 'It was deleted, or made on another phone. Nothing was saved.',
          actions: [_Button('Scan next sheet', flow.setAside, filled: true)],
        ),
      },
    );
  }

  /// "Quiz · class", for the cards of the any-quiz scanner: from Home nothing was selected, so each card says where.
  String? _home(SheetCard c) => flow.quizId == null ? '${c.quiz.name} · ${c.list.name}' : null;

  /// The short class name, unless another class in [all] has the same one: Grade 7 Narra and Grade 8 Narra are told apart by the full name.
  String _pickName(ClassList k, List<ClassList> all) =>
      all.where((o) => shortClassName(o.name) == shortClassName(k.name)).length > 1 ? k.name : shortClassName(k.name);

  String _noScore(SheetCard c) => c.sheet.grade == null ? ', no score yet' : '';

  Widget _disc(Color bg, Widget icon) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
    child: icon,
  );

  Widget _classLine(Palette p, ClassList c, double size) => Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
    ClassDot(c),
    Flexible(child: Text(c.name, style: sheetText(size, color: p.muted))),
  ]);

  /// The student under a moved card's rule: name, one detail line, and the score.
  Widget _movedBlock(Palette p, SheetCard c, String name, Widget detail, Widget answers) => Container(
    margin: const EdgeInsets.only(top: 11),
    padding: const EdgeInsets.only(top: 11),
    decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
    child: Row(spacing: 12, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
          Text(name, style: sheetText(15, weight: FontWeight.w800, color: p.ink)),
          detail,
          if (c.tryNo != null) Text('Saved as try ${c.tryNo}', style: sheetText(12, weight: FontWeight.w700, color: p.muted)),
        ]),
      ),
      answers,
    ]),
  );

  /// The score (owner, 2026-12-22; it was the answers read) and how many answers are blank. No score while something is left to
  /// check or there is no key; a quiz with no points has none, so its answers read show instead.
  Widget _answers(BuildContext context, SheetCard c, {double size = 22}) {
    final p = context.palette;
    final toCheck = c.sheet.toCheck;
    final max = c.sheet.grade?.maxScore ?? 0, score = max == 0 ? null : c.sheet.score;
    // only blanks that cost points: not an ungraded question's, nor one everyone gets
    final blank = score == null ? 0 : c.sheet.grade!.questions.where((q) => isBlank(q.response) && q.points < q.maxPoints).length;
    final (read, total) = answersRead(c);
    final (value, say, label) = score != null
        ? ('${fmtNum(score)}/${fmtNum(max)}', '${fmtNum(score)} out of ${fmtNum(max)}', 'score')
        : c.sheet.grade != null && max == 0
            ? ('$read/$total', '$read of $total', 'answers read')
            : (null, null, null);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (value != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, semanticsLabel: say, style: sheetText(size, weight: FontWeight.w800, color: p.ink).copyWith(height: 1.1)),
          ),
        if (label != null) Text(label, style: sheetText(12, color: p.muted)),
        if (blank > 0) Text('$blank blank', style: sheetText(12, weight: FontWeight.w700, color: p.ink)),
        if (toCheck > 0)
          Text(
            '$toCheck to check',
            style: sheetText(12, weight: FontWeight.w700, color: p.ink),
          ),
      ],
    );
    // a long score at large text shrinks, so the name keeps its room
    return ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .35), child: column);
  }

  Widget _alreadyScanned(BuildContext context, AlreadyScanned c) {
    final time = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(c.savedAt));
    final day = '${months[c.savedAt.month - 1]} ${c.savedAt.day}';
    final String line;
    final List<_Button> row;
    _Button? wide;
    if (!c.canRetake) {
      // no student, so no tries to count: the two choices there always were
      line = 'Their sheet was saved at $time. Keep that one, or replace it with this scan?';
      row = [
        _Button('Keep first', () => _answer(context, ScanAnswer.keepFirst)),
        _Button('Replace', () => _answer(context, ScanAnswer.replace), filled: true),
      ];
    } else {
      final many = c.tries > 1;
      line = many
          ? '${c.tries} tries saved, the last $day. Save this as try ${c.tries + 1}, or keep just those?'
          : c.sameDay
              ? 'A sheet was saved today, $time. Replace it, keep it, or save this as a retake?'
              : 'A sheet was saved $day, $time. Save this as a retake, or keep just one?';
      final keep = _Button(many ? "Don't save" : 'Keep first', () => _answer(context, ScanAnswer.keepFirst));
      final replace = _Button(many ? 'Replace try ${c.replaceNo}' : 'Replace', () => _answer(context, ScanAnswer.replace), filled: c.sameDay);
      final retake = _Button(many ? 'Save as try ${c.tries + 1}' : 'Save as retake', () => _retake(context, c), filled: !c.sameDay);
      // the buttons keep their places: only the filled one moves down under the row
      row = [keep, c.sameDay ? retake : replace];
      wide = c.sameDay ? replace : retake;
    }
    return _Shell(
      // after a mis-pick the new sheet is already saved apart: this lets the teacher leave it there
      onClose: c.sheetSaved ? flow.setAside : null,
      close: c.sheetSaved ? 'Close, the new sheet stays unmatched' : null,
      leading: _disc(const Color(0xFF23262A), BoardIcons.copy(size: 22, color: Colors.white)),
      title: 'Already scanned: ${c.name}',
      line: line,
      // the teacher is always told where a sheet is going when that is not the quiz and class being scanned
      place: flow.quizId == null || c.quiz.id != flow.quizId || c.list.id != flow.classId ? '${c.quiz.name} · ${c.list.name}' : null,
      actions: row,
      wide: wide,
    );
  }

  /// Save as retake: the first time on a quiz the teacher says which score counts; Back saves nothing.
  Future<void> _retake(BuildContext context, AlreadyScanned c) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final ok = await ensureRetakeRule(context, db, c.quiz, action: 'Save as retake');
      if (ok && context.mounted) await _answer(context, ScanAnswer.saveRetake);
    } catch (_) {
      messenger?.showSnackBar(const SnackBar(content: Text("Couldn't do that. Try again.")));
    }
  }

  Future<void> _answer(BuildContext context, Object choice) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await flow.answer(choice);
    } catch (_) {
      messenger?.showSnackBar(const SnackBar(content: Text("Couldn't do that. Try again.")));
    }
  }

  Future<void> _pick(BuildContext context, SheetCard c) async {
    final student = await pickStudent(context, db, c.quiz.id);
    if (student != null && context.mounted) await _answer(context, student);
  }

  Future<void> _add(BuildContext context, SheetCard c) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(c.sheet.studentId, c.list.name),
    );
    if (name != null && context.mounted) await _answer(context, NewStudent(name));
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.id, this.className);
  final String id, className;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Add ID ${widget.id} to ${widget.className}'),
    content: TextField(
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(labelText: "Student's name"),
      onChanged: (_) => setState(() {}),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        onPressed: _name.text.trim().isEmpty ? null : () => Navigator.pop(context, _name.text.trim()),
        child: const Text('Add'),
      ),
    ],
  );
}

/// A card's button: 44 drawn, the tap area padded to 48. [strong] is the darker border of the ask cards.
class _Button extends StatelessWidget {
  const _Button(this.label, this.onPressed, {this.filled = false, this.strong = false});
  final String label;
  final VoidCallback onPressed;
  final bool filled, strong;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      tapTargetSize: MaterialTapTargetSize.padded,
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      textStyle: WidgetStatePropertyAll(sheetText(15, weight: FontWeight.w700)),
      side: filled ? null : WidgetStatePropertyAll(BorderSide(color: strong ? p.muted : p.outline)),
    );
    final text = Text(label, textAlign: TextAlign.center); // a long class name wraps; the buttons of a row grow together
    return filled
        ? FilledButton(style: style, onPressed: onPressed, child: text)
        : OutlinedButton(style: style, onPressed: onPressed, child: text);
  }
}

/// The card's frame, always paper: yellow is only ever a small pill or a disc (exam R1). [band] is the black strip of a moved sheet;
/// [close] is the X (its tooltip), which sets the sheet aside. [actions] share the width of one row, or stack from three;
/// [wide] is one more full-width button below them.
class _Shell extends StatelessWidget {
  const _Shell({
    this.leading,
    this.band,
    required this.title,
    this.titleSize = 17,
    this.titleDot,
    this.line,
    this.lineWidget,
    this.lineSize = 13,
    this.place,
    this.extra = const [],
    this.block,
    this.trailing,
    this.actions = const [],
    this.wide,
    this.close,
    this.onTap,
    this.onClose,
  });

  final Widget? leading, trailing, block, lineWidget, wide;
  final String? band, line, place, close;
  final String title;
  final double titleSize, lineSize;
  final Color? titleDot;
  final List<Widget> extra, actions;
  final VoidCallback? onTap, onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final titleText = Text(title, style: sheetText(titleSize, weight: FontWeight.w800, color: p.ink).copyWith(height: titleSize > 17 ? 1.2 : null));
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            crossAxisAlignment: leading != null && lineWidget == null && block == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            children: [
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (titleDot != null)
                      Row(spacing: 8, children: [
                        Container(width: 14, height: 14, decoration: BoxDecoration(color: titleDot, shape: BoxShape.circle)),
                        Expanded(child: titleText),
                      ])
                    else
                      titleText,
                    if (line != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(line!, style: sheetText(lineSize, color: p.muted).copyWith(height: lineSize == 12 ? null : lineSize == 14 ? 1.3 : 1.4)),
                      ),
                    ?lineWidget,
                    if (place != null) Text(place!, style: sheetText(12, color: p.muted)),
                    ...extra,
                  ],
                ),
              ),
              ?trailing,
              // room for the X, which sits in the card's corner (a 48 box that really takes taps)
              if (close != null) const SizedBox(width: 33, height: 22),
            ],
          ),
          ?block,
          if (actions.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: close != null ? 10 : 12),
              // many classes scroll within the free height, so every option can be reached
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
                child: SingleChildScrollView(
                  child: actions.length > 2
                      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: actions)
                      : IntrinsicHeight(child: Row(spacing: 8, crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final a in actions) Expanded(child: a)])),
                ),
              ),
            ),
          if (wide != null) Padding(padding: const EdgeInsets.only(top: 6), child: wide),
        ],
      ),
    );
    final body = close == null
        ? content
        : Stack(children: [
            content,
            Positioned(
              top: 1,
              right: 1,
              child: IconButton(
                tooltip: close,
                style: IconButton.styleFrom(fixedSize: const Size(48, 48)),
                color: p.ink,
                icon: BoardIcons.close(size: 20, stroke: 2.4),
                onPressed: onClose,
              ),
            ),
          ]);
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: ColoredBox(
        color: p.paper,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (band != null)
              Container(
                color: p.ink,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(spacing: 10, children: [
                  BoardIcons.arrowRight(size: 20, color: p.paper, stroke: 2.4),
                  Expanded(child: Text(band!, style: sheetText(15, weight: FontWeight.w800, color: p.paper))),
                ]),
              ),
            body,
          ],
        ),
      ),
    );
    return onTap == null ? card : InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap, child: card);
  }
}

String _keepTyped(SheetRow typed) => typed.typedScore == null ? 'Keep the typed answers' : 'Keep the typed score';

/// The same question as a dialog, for matching a sheet on the check screen. True keeps the scan, false the typed result, null cancels.
Future<bool?> askKeepWhich(BuildContext context, {required String firstName, required SheetRow typed, required Quiz quiz}) => showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$firstName has a typed result'),
        content: Text('$firstName has ${typedPhrase(quiz, typed)}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(_keepTyped(typed))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Keep the scan')),
        ],
      ),
    );
