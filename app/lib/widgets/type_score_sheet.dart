import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/quiz_data.dart';
import '../theme.dart';
import 'backup_sheet.dart' show SheetButtons;
import 'page.dart';
import 'set_tabs.dart';
import 'quiz_form.dart' show FieldWithLabel;
import 'status_pill.dart' show markLabel;

/// Reasons a result was typed, as stored and as shown.
const typedReasons = {'lost': 'Lost sheet', 'oral': 'Oral or make-up', 'other': 'Other'};

/// "Ana is marked Excused. Replace it with the typed score?" (what: "typed score" or "typed answers"). True replaces.
Future<bool> confirmReplaceMark(BuildContext context, String firstName, String mark, String what) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text('$firstName is marked ${markLabel(mark)}. Replace it with the $what?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
        ],
      ),
    ) ==
    true;

/// Types a score for [student] on [quiz], or changes the typed result [sheet]. Saves itself; the screens behind follow the database.
Future<void> showTypeScoreSheet(BuildContext context, AppDb db, {required Quiz quiz, required Student student, String? mark, SheetRow? sheet}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(children: [const SheetHandle(), TypeScoreSheet(db, quiz, student, mark, sheet)]),
      ),
    );

/// The optional reason a result was typed: tap one to choose it, tap it again to clear it.
class ReasonChips extends StatelessWidget {
  const ReasonChips(this.reason, this.onChanged, {super.key});
  final String? reason;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: 'Reason, optional',
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Reason (optional)', style: sheetText(14, color: context.palette.muted)),
          for (final e in typedReasons.entries)
            ChoiceChip(label: Text(e.value), selected: reason == e.key, onSelected: (on) => onChanged(on ? e.key : null)),
        ]),
      );
}

class TypeScoreSheet extends StatefulWidget {
  const TypeScoreSheet(this.db, this.quiz, this.student, this.mark, this.sheet, {super.key});

  final AppDb db;
  final Quiz quiz;
  final Student student;
  final String? mark;
  final SheetRow? sheet;

  @override
  State<TypeScoreSheet> createState() => _TypeScoreSheetState();
}

class _TypeScoreSheetState extends State<TypeScoreSheet> {
  late final _score = TextEditingController(text: switch (widget.sheet?.typedScore) { final v? => _shown(v), _ => '' });
  late String? _reason = widget.sheet?.typedReason;
  late var _keys = QuizKeys(widget.quiz, const []); // its sets' keys, once loaded
  late var _letter = widget.sheet?.setLetter ?? 'A';
  Map<String, dynamic>? get _key => _keys.of(_letter);
  var _busy = false;

  /// The set matters only when the totals differ, or Set A has no key to go by. A result being changed keeps its set.
  bool get _askSet => widget.sheet == null && _keys.sets.isNotEmpty && !_keys.none && (_keys.total == null || _keys.of('A') == null);

  @override
  void initState() {
    super.initState();
    keysOf(widget.db, widget.quiz).then((keys) {
      if (!mounted || keys.sets.isEmpty) return;
      setState(() {
        _keys = keys;
        if (_askSet) _letter = keys.letters.firstWhere((l) => keys.of(l) != null);
      });
    });
  }

  @override
  void dispose() {
    _score.dispose();
    super.dispose();
  }

  double get _max => maxScoreOf(_key!);
  double get _step => switch (typedScoreStep(_key!)) { 0 => 1, final x => x }; // a key of all 0-point items: treat as 1

  static String _shown(double v) => v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  /// The value typed, or null when empty or not a number.
  double? get _value => double.tryParse(_score.text.trim().replaceAll(',', '.'));

  /// What is wrong with the typed value; null when it is fine or still empty.
  String? get _problem {
    if (_score.text.trim().isEmpty) return null;
    final v = _value;
    if (v == null || !v.isFinite || v < 0) return 'Type a number from 0 to ${fmtNum(_max)}';
    if (v > _max + 1e-9) return 'The most is ${fmtNum(_max)}';
    final n = v / _step;
    if ((n - n.round()).abs() > 1e-6) return _step == 1 ? 'Use a whole number, like ${v.floor()}' : 'Use steps of ${_shown(_step)}';
    return null;
  }

  Future<void> _save() async {
    final v = _value;
    if (_busy || v == null || _problem != null) return setState(() {});
    final nav = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final s = widget.sheet, mark = widget.mark;
    if (mark != null && !await confirmReplaceMark(context, firstNameOf(widget.student.name), mark, 'typed score')) return;
    _busy = true;
    try {
      if (s == null) {
        await widget.db.addTypedSheet(quizId: widget.quiz.id, classListId: widget.student.classListId, studentRowId: widget.student.id, score: v, reason: _reason, setLetter: _askSet && _letter != 'A' ? _letter : null);
      } else {
        await widget.db.updateTypedSheet(s.id, score: v, reason: Value(_reason));
      }
      nav.pop();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't save. Try again.")));
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        Eyebrow(widget.quiz.name, padding: EdgeInsets.zero),
        Semantics(header: true, child: Text(widget.sheet == null ? 'Type a score' : 'Change score', style: sheetText(23, weight: FontWeight.w800, color: p.ink))),
        Text(lastFirst(widget.student.name), style: sheetText(15, color: p.muted)),
        if (_askSet) SetTabs(letters: _keys.letters, selected: _letter, onChanged: (l) => setState(() => _letter = l)),
        if (_key == null)
          Text(_askSet ? 'Set the answer key of Set $_letter first' : 'Set the answer key first', style: sheetText(16, weight: FontWeight.w700, color: p.ink))
        else ...[
          FieldWithLabel(
            'Score',
            child: TextField(
              controller: _score,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: sheetText(20, weight: FontWeight.w700, color: p.ink),
              decoration: InputDecoration(suffixText: '/ ${fmtNum(_max)}', errorText: _problem),
              onChanged: (_) => setState(() {}),
            ),
          ),
          ReasonChips(_reason, (r) => setState(() => _reason = r)),
        ],
        if (_key == null)
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))
        else
          SheetButtons('Save', onConfirm: _save),
      ]),
    );
  }
}
