import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/quiz_data.dart';
import '../screens/scan_flow.dart';
import '../theme.dart';
import 'pick_student_sheet.dart';

const cantReadText =
    "Too blurry, or a corner of the sheet is hidden. Hold the phone steady and fit all four corners in the frame.";

/// "18/20": the answers the scanner found, never a score.
String answersRead(SheetCard c) {
  final t = templateOf(c.quiz);
  final questions = t.questions.where((q) => q.answerType != 'code');
  bool read(Object? r) => r != null && r != '' && !(r is List && r.isEmpty);
  return '${questions.where((q) => read(c.sheet.responses[q.id])).length}/${questionCount(t)}';
}

/// The scanner's card for [card]. [onFix] opens the check screen for a sheet.
class ScanCardView extends StatelessWidget {
  const ScanCardView({super.key, required this.card, required this.flow, required this.db, required this.onFix});

  final ScanCard card;
  final ScanFlow flow;
  final AppDb db;
  final void Function(SheetCard) onFix;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: switch (card) {
        Saved c => _Shell(
          onClose: flow.setAside,
          leading: _tick(p),
          title: c.sheet.name,
          line: flow.quizId == null ? '${c.quiz.name} · ${c.list.name}' : '${c.sheet.studentId} · Saved',
          trailing: _answers(context, c),
        ),
        SavedNoKey c => _Shell(
          onClose: flow.setAside,
          leading: _tick(p),
          title: 'Saved to ${c.quiz.name}, no score yet',
          line: 'That quiz has no answer key. Scores appear once you add it.',
          place: _home(c),
          extra: flow.quizId == null ? [Text(c.sheet.name, style: sheetText(15, weight: FontWeight.w700, color: p.ink))] : const [],
          actions: [_Button('Scan next sheet', flow.setAside)],
        ),
        CheckQuestion c => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: c.sheet.name,
          line: 'Check Q${c.label}',
          place: _home(c),
          hint: 'Tap to fix now',
          onTap: () => onFix(c),
        ),
        MovedQuiz c => _Shell(
          onClose: flow.setAside,
          band: 'This sheet is from another quiz',
          title: 'Saved to ${c.quiz.name}${_noScore(c)}',
          line: c.from == null ? null : 'Not ${c.from!.name}. Nothing was added to it.',
          extra: [
            Text(
              c.unmatched ? 'Sheet not matched' : c.sheet.name,
              style: sheetText(15, weight: FontWeight.w700, color: p.ink),
            ),
            Text(c.list.name, style: sheetText(12, color: p.muted)),
          ],
          trailing: _answers(context, c),
        ),
        MovedClass c => _Shell(
          onClose: flow.setAside,
          band: 'This student is in another class',
          title: 'Saved to ${c.list.name}${_noScore(c)}',
          line: c.from == null ? null : 'Same quiz, not ${c.from!.name}.',
          extra: [
            Text(
              c.sheet.name,
              style: sheetText(15, weight: FontWeight.w700, color: p.ink),
            ),
            Text(c.quiz.name, style: sheetText(12, color: p.muted)),
          ],
          trailing: _answers(context, c),
        ),
        NoStudentId c => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: 'No student ID',
          line: 'The ID bubbles are empty or unclear. Pick the student, or leave it unmatched for now.',
          place: flow.quizId == null ? '${c.quiz.name} · ${c.list.name}' : 'Saved in ${c.list.name}',
          close: 'Close',
          actions: [
            _Button('Leave unmatched', () => _answer(context, ScanAnswer.leaveUnmatched)),
            _Button('Pick student', () => _pick(context, c), filled: true),
          ],
        ),
        UnknownId c => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: 'Unknown ID ${c.sheet.studentId}',
          line: "This ID isn't on any class list. It may be miscopied.",
          place: flow.quizId == null ? '${c.quiz.name} · ${c.list.name}' : 'Saved in ${c.list.name}',
          close: 'Close',
          actions: [
            _Button('Add to class', () => _add(context, c)),
            _Button('Pick student', () => _pick(context, c), filled: true),
          ],
        ),
        LeftUnmatched c => _Shell(
          onClose: flow.setAside,
          title: 'Sheet not matched',
          line: 'Saved to ${c.list.name}, with no student.',
          place: _home(c),
          actions: [_Button('Scan next sheet', flow.setAside, filled: true)],
        ),
        AlreadyScanned c => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: 'Already scanned: ${c.name}',
          line:
              'Their sheet was saved at ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(c.savedAt))}. '
              'Keep that one, or replace it with this scan?',
          // the teacher is always told where a sheet is going when that is not the quiz and class being scanned
          place: flow.quizId == null || c.quiz.id != flow.quizId || c.list.id != flow.classId ? '${c.quiz.name} · ${c.list.name}' : null,
          close: c.sheetSaved ? 'Close, the new sheet stays unmatched' : 'Keep first and set this sheet aside',
          actions: [
            _Button('Keep first', () => _answer(context, ScanAnswer.keepFirst)),
            _Button('Replace', () => _answer(context, ScanAnswer.replace), filled: true),
          ],
        ),
        WhichClass c => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: c.readId == null ? 'Which class is this sheet for?' : 'Which class is ID ${c.readId} in?',
          line: c.readId == null
              ? '${c.quiz.name} is used by more than one class.'
              : 'This ID is on more than one class list for ${c.quiz.name}.',
          close: 'Set this sheet aside, nothing is saved',
          actions: [
            for (final k in c.options) _Button(k.name, () => _answer(context, k)),
            if (c.stackOf case final s?) _Button('All of this stack is ${s.name}', () => _answer(context, AllOfStack(s)), filled: true),
          ],
        ),
        AddClass c => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: c.options.length == 1
              ? "${c.options.single.$2.name}'s class isn't on this quiz"
              : "This student's class isn't on this quiz",
          line: c.options.length == 1
              ? "${c.options.single.$1.name} doesn't use ${c.quiz.name}."
              : "They are in ${joinNames([for (final (k, _) in c.options) k.name])}, which don't use ${c.quiz.name}.",
          close: 'Set this sheet aside, nothing is saved',
          actions: [
            _Button('Leave unmatched', () => _answer(context, ScanAnswer.leaveUnmatched)),
            for (final (k, _) in c.options) _Button('Add ${k.name} to quiz', () => _answer(context, k), filled: true),
          ],
        ),
        ClassToAdd c =>
          c.options.isEmpty
              ? _Shell(
                  onClose: flow.setAside,
                  attention: true,
                  title: 'Add a class first',
                  line: 'There are no classes on this phone yet. Add one under Classes, then scan this sheet again. Nothing was saved.',
                  close: 'Close',
                )
              : _Shell(
                  onClose: flow.setAside,
                  attention: true,
                  title: 'Which class took this quiz?',
                  line: 'Pick one. It is added to ${c.quiz.name}, and this sheet is saved there.',
                  close: 'Set this sheet aside, nothing is saved',
                  actions: [for (final k in c.options) _Button(k.name, () => _answer(context, k))],
                ),
        Trouble c => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: c.saved ? 'Sheet saved' : "Couldn't save this sheet",
          line: c.saved
              ? 'It was saved, but this card could not be shown. Find it in Results.'
              : 'Nothing was saved. Scan it again.',
          actions: [_Button('Scan next sheet', flow.setAside, filled: true)],
        ),
        CantRead() => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: "Can't read this sheet",
          line: cantReadText,
          actions: [_Button('Retake', flow.setAside, filled: true)],
        ),
        NotOnPhone() => _Shell(
          onClose: flow.setAside,
          attention: true,
          title: "This quiz isn't on this phone",
          line: 'It was deleted, or made on another phone. Nothing was saved.',
          actions: [_Button('Scan next sheet', flow.setAside, filled: true)],
        ),
      },
    );
  }

  /// "Quiz · class", for the cards of the any-quiz scanner: from Home nothing was selected, so each card says where.
  String? _home(SheetCard c) => flow.quizId == null ? '${c.quiz.name} · ${c.list.name}' : null;

  String _noScore(SheetCard c) => c.quiz.keyJson == null ? ', no score yet' : '';

  Widget _tick(Palette p) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle),
    child: Icon(Icons.check, size: 22, color: p.paper),
  );

  Widget _answers(BuildContext context, SheetCard c) {
    final p = context.palette;
    final toCheck = c.sheet.toCheck;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          answersRead(c),
          style: sheetText(22, weight: FontWeight.w800, color: p.ink).copyWith(height: 1.1),
        ),
        Text('answers read', style: sheetText(12, color: p.muted)),
        if (toCheck > 0)
          Text(
            '$toCheck to check',
            style: sheetText(12, weight: FontWeight.w700, color: p.ink),
          ),
      ],
    );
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

class _Button extends StatelessWidget {
  const _Button(this.label, this.onPressed, {this.filled = false});
  final String label;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(minimumSize: const WidgetStatePropertyAll(Size(48, 48)));
    return filled
        ? FilledButton(style: style, onPressed: onPressed, child: Text(label))
        : OutlinedButton(style: style, onPressed: onPressed, child: Text(label));
  }
}

/// The card's frame. [attention] makes it the yellow "needs you" card; [band] is the black strip of a moved sheet;
/// [close] is the X (its tooltip), which sets the sheet aside.
class _Shell extends StatelessWidget {
  const _Shell({
    this.leading,
    this.band,
    required this.title,
    this.line,
    this.hint,
    this.place,
    this.extra = const [],
    this.trailing,
    this.actions = const [],
    this.attention = false,
    this.close,
    this.onTap,
    required this.onClose,
  });

  final Widget? leading, trailing;
  final String? band, line, hint, place, close;
  final String title;
  final List<Widget> extra, actions;
  final bool attention;
  final VoidCallback? onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = attention ? p.onNeedsYou : p.ink;
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: sheetText(17, weight: FontWeight.w800, color: fg),
                    ),
                    if (line != null) Text(line!, style: sheetText(15, color: attention ? fg : p.muted)),
                    if (place != null) Text(place!, style: sheetText(12, color: attention ? fg : p.muted)),
                    if (hint != null)
                      Text(
                        hint!,
                        style: sheetText(15, weight: FontWeight.w700, color: fg),
                      ),
                    ...extra,
                  ],
                ),
              ),
              ?trailing,
              if (close != null)
                IconButton(
                  tooltip: close,
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  color: fg,
                  icon: const Icon(Icons.close),
                  onPressed: onClose,
                ),
            ],
          ),
          // many classes scroll within the free height, so every option can be reached
          if (actions.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
              child: SingleChildScrollView(child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
            ),
        ],
      ),
    );
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: ColoredBox(
        color: attention ? p.needsYou : p.paper,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (band != null)
              Container(
                color: cameraBlack,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  band!,
                  style: sheetText(13, weight: FontWeight.w800, color: Colors.white),
                ),
              ),
            body,
          ],
        ),
      ),
    );
    return onTap == null ? card : InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap, child: card);
  }
}
