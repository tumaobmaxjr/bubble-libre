import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'item_scoring_sheet.dart' show HowToScore, PointsStepper, pointsValue;
import 'page.dart' show largeText;
import 'paper_switch.dart';
import 'quiz_form.dart';

/// The choices a section can be set to; 0 stands for True / False.
const trueFalse = 0;
const sectionChoices = [(trueFalse, 'T / F'), (3, 'A to C'), (4, 'A to D'), (5, 'A to E')];

/// What Add section adds.
Map<String, dynamic> newSection() => {'type': 'options', 'options': 4, 'count': 10};

bool isSelectAll(Map<String, dynamic> s) => s['type'] == 'multi_select';

/// A section the form can change; any other is kept as it is.
bool isFormSection(Map<String, dynamic> s) =>
    s['type'] == 'true_false' || ((s['type'] == 'options' || isSelectAll(s)) && const {3, 4, 5}.contains(s['options']));

/// [s] with the choices [c]; its points and count stay, and select-all unless True / False, which has one answer.
Map<String, dynamic> withChoices(Map<String, dynamic> s, int c) => c == trueFalse
    ? ({...s, 'type': 'true_false'}..remove('options')..remove('scoring'))
    : {...s, 'type': isSelectAll(s) ? 'multi_select' : 'options', 'options': c};

/// [s] with more than one right letter to shade, or one. A way to score is for select-all only.
Map<String, dynamic> withSelectAll(Map<String, dynamic> s, bool on) =>
    on ? {...s, 'type': 'multi_select'} : ({...s, 'type': 'options'}..remove('scoring'));

/// The Select all that apply switch of a lettered section and, while it is on, how it scores. Nothing for other types.
class SelectAllField extends StatelessWidget {
  const SelectAllField({super.key, required this.section, required this.number, required this.onChanged});
  final Map<String, dynamic> section;
  final int number; // 1 for the first, for a screen reader
  final ValueChanged<Map<String, dynamic>> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = section, on = isSelectAll(s);
    void flip() => onChanged(withSelectAll(s, !on));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (isFormSection(s) && s['type'] != 'true_false')
        MergeSemantics(
          child: InkWell(
            onTap: flip,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(spacing: 12, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Select all that apply', semanticsLabel: 'Select all that apply in section $number', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
                    Text('Students shade every right letter.', style: sheetText(13, color: p.muted)),
                  ]),
                ),
                PaperSwitch(value: on, onChanged: (_) => flip()),
              ]),
            ),
          ),
        ),
      if (on) ...[
        const SizedBox(height: 10),
        Text('How to score', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
        Semantics(
          label: 'How to score section $number',
          child: HowToScore(
            value: s['scoring'] as String? ?? 'exact',
            onChanged: (v) => onChanged(v == 'exact' ? ({...s}..remove('scoring')) : {...s, 'scoring': v}),
          ),
        ),
      ],
    ]);
  }
}

/// A card with the section's title, as New and Edit quiz draw each one.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, this.detail, this.action, required this.children});
  final String title;
  final String? detail;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(border: Border.all(color: p.outline), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: sheetText(17, weight: FontWeight.w800)),
              if (detail != null) Text(detail!, style: sheetText(13, color: p.muted)),
            ]),
          ),
          ?action,
        ]),
        const SizedBox(height: 10),
        ...children,
      ]),
    );
  }
}

class AddSectionButton extends StatelessWidget {
  const AddSectionButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: sheetText(17, weight: FontWeight.w800),
        ),
        onPressed: onPressed,
        icon: Icon(Icons.add_circle, size: 24, color: context.scanGlyph), // the canvas's yellow on ink, as on Scan
        label: const Text('Add section'),
      );
}

/// The sections of a quiz that has several, or one of an older type: each card changes its own choices, number of
/// questions and points. They print in this order. [onChanged] gets them all after every change.
class SectionCards extends StatefulWidget {
  const SectionCards({super.key, required this.sections, required this.onChanged});

  final List<Map<String, dynamic>> sections;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<SectionCards> createState() => _SectionCardsState();
}

class _SectionCardsState extends State<SectionCards> {
  /// One per section, in order: each card keeps its field when one above it goes.
  late final _counts = [for (final s in widget.sections) _field(s)];

  static TextEditingController _field(Map<String, dynamic> s) => TextEditingController(text: '${s['count'] as int? ?? 0}');

  @override
  void didUpdateWidget(SectionCards old) {
    super.didUpdateWidget(old);
    for (final s in widget.sections.skip(_counts.length)) {
      _counts.add(_field(s)); // Add section
    }
  }

  @override
  void dispose() {
    for (final c in _counts) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(int i, Map<String, dynamic> s) => widget.onChanged([...widget.sections]..[i] = s);

  void _step(int i, int by) {
    final s = widget.sections[i];
    final n = ((s['count'] as int? ?? 0) + by).clamp(1, 100);
    _counts[i].text = '$n';
    _set(i, {...s, 'count': n});
  }

  /// Asks first: the section's settings go with it, and there is no undo.
  Future<void> _askRemove(int i) async {
    final s = widget.sections[i], n = questionsIn(s), field = _counts[i];
    final red = context.palette.red;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: red, size: 32),
        title: Text('Remove section ${i + 1}?'),
        content: Text(n == 1 ? 'Its question is removed too.' : 'Its $n questions are removed too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    final now = _counts.indexOf(field);
    if (yes == true && mounted && now >= 0) _remove(now);
  }

  void _remove(int i) {
    final gone = _counts.removeAt(i);
    WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose()); // its field is still on screen this frame
    widget.onChanged([...widget.sections]..removeAt(i));
  }

  @override
  Widget build(BuildContext context) {
    var next = 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
      for (final (i, s) in widget.sections.indexed)
        () {
          final first = next;
          next += questionsIn(s);
          return _card(i, s, first);
        }(),
    ]);
  }

  /// [label] beside [stepper]; above it at large text, where a word would break.
  Widget _labelled(String label, Widget stepper) {
    final text = Text(label, style: sheetText(14, weight: FontWeight.w700, color: context.palette.muted));
    return largeText(context)
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [text, stepper])
        : Row(spacing: 8, children: [Expanded(child: text), stepper]);
  }

  Widget _card(int i, Map<String, dynamic> s, int first) {
    final p = context.palette;
    final n = questionsIn(s);
    final editable = isFormSection(s);
    final section = i + 1;
    final count = s['count'] as int? ?? 0;
    return SectionCard(
      key: ObjectKey(_counts[i]),
      title: 'Section $section',
      detail: n <= 1 ? 'Question $first' : 'Questions $first to ${first + n - 1}',
      action: editable && widget.sections.length > 1
          ? IconButton(
              tooltip: 'Remove section $section',
              onPressed: () => _askRemove(i),
              icon: const Icon(Icons.delete_outline, size: 20),
              style: IconButton.styleFrom(
                foregroundColor: p.red,
                backgroundColor: p.dangerSoft,
                fixedSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.padded,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            )
          : null,
      children: [
        if (editable)
          PillChoice<int>(
            options: sectionChoices,
            current: s['type'] == 'true_false' ? trueFalse : s['options'] as int,
            onPick: (c) => _set(i, withChoices(s, c)),
          )
        else ...[
          Text('Question type (kept as it is)', style: sheetText(13, weight: FontWeight.w700, color: p.muted)),
          const SizedBox(height: 6),
          Text(sectionLabel(s), style: sheetText(15, weight: FontWeight.w700)),
          Text(n == 1 ? '1 question' : '$n questions', style: sheetText(13, color: p.muted)),
        ],
        if (editable) ...[
          const SizedBox(height: 10),
          _labelled('Questions', Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
            StepButton(
              icon: Icons.remove,
              label: 'Fewer questions in section $section',
              onPressed: count <= 1 ? null : () => _step(i, -1),
            ),
            SizedBox(
              width: max(60, MediaQuery.textScalerOf(context).scale(18) * 2 + 24), // three digits at large text too
              child: Semantics(
                label: 'Questions in section $section',
                child: TextField(
                  key: ValueKey('section-count-$i'),
                  controller: _counts[i],
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: sheetText(18, weight: FontWeight.w800),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                  decoration: InputDecoration(
                    hintText: '0',
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.outline)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.ink, width: 2)),
                  ),
                  onTap: () => _counts[i].selection = TextSelection(baseOffset: 0, extentOffset: _counts[i].text.length), // type over it
                  onSubmitted: (_) => FormPage.reveal(context),
                  onChanged: (text) => _set(i, {...s, 'count': int.tryParse(text) ?? 0}),
                ),
              ),
            ),
            StepButton(
              icon: Icons.add,
              label: 'More questions in section $section',
              onPressed: count >= 100 ? null : () => _step(i, 1),
            ),
          ])),
        ],
        // points and scoring are not layout: a kept section changes them too
        const SizedBox(height: 8),
        _labelled('Points each', PointsStepper(
          points: (s['points'] as num?)?.toDouble() ?? 1,
          what: ' in section $section',
          onChanged: (x) => _set(i, x == 1 ? ({...s}..remove('points')) : {...s, 'points': pointsValue(x)}),
        )),
        SelectAllField(section: s, number: section, onChanged: (x) => _set(i, x)),
      ],
    );
  }
}
