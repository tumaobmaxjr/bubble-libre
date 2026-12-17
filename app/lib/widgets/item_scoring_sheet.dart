import 'package:flutter/material.dart';

import '../data/grade.dart' show scoreQuestion;
import '../theme.dart';
import 'quiz_form.dart' show StepButton;

/// The four ways to score a select-all item (spec 2026-12-14), as the teacher reads them.
const selectAllRules = {
  'exact': 'All or nothing',
  'partial_right': 'Count each right answer',
  'partial': 'Right answers minus wrong ones',
  'partial_letters': 'Each letter right or wrong',
};

/// "2", "1.5": points without a needless ".0".
String pointsText(double p) => p == p.roundToDouble() ? '${p.toInt()}' : '$p';

/// A points value as the key and the quiz spec store it: 2, not 2.0.
num pointsValue(double p) => p == p.roundToDouble() ? p.toInt() : p;

/// − points +, in 0.5 steps from 0.5 to 100. [what] ends the buttons' names: "More points in section 2".
class PointsStepper extends StatelessWidget {
  const PointsStepper({super.key, required this.points, required this.onChanged, this.what = ''});
  final double points;
  final ValueChanged<double> onChanged;
  final String what;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
        StepButton(icon: Icons.remove, label: 'Fewer points$what', onPressed: points > 0.5 ? () => onChanged(points - 0.5) : null),
        SizedBox(
            width: 60,
            child: Text(pointsText(points), textAlign: TextAlign.center, style: sheetText(17, weight: FontWeight.w800, color: context.palette.ink))),
        StepButton(icon: Icons.add, label: 'More points$what', onPressed: points < 100 ? () => onChanged(points + 0.5) : null),
      ]);
}

/// Each way in a sentence, under its name.
const _meaning = {
  'exact': 'Every right letter, and no wrong one.',
  'partial_right': 'Wrong letters take nothing away, so shading every letter gets full points.',
  'partial': 'Each wrong letter cancels a right one.',
  'partial_letters': 'Right letters shaded and wrong letters left blank both count. Example: A to D.',
};

/// What [shaded] earns under [rule] in the examples, where A and C are right out of A to D, from the app's own scoring.
String _example(String rule, List<String> shaded) => pointsText(scoreQuestion(shaded, {
      'answer': const ['A', 'C'],
      'scoring': rule,
      'options': 4,
    }));

/// How a select-all section scores, with what it means and an example. Tap to change.
class HowToScore extends StatelessWidget {
  const HowToScore({super.key, required this.value, required this.number, required this.onChanged});
  final String value;
  final int number; // the section's, 1 for the first
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () async {
            final r = await showHowToScoreSheet(context, title: 'Section $number', current: value);
            if (r != null) onChanged(r);
          },
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(spacing: 8, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                  Text('How to score', semanticsLabel: 'How to score section $number', style: sheetText(14, weight: FontWeight.w700, color: p.muted)),
                  Text(selectAllRules[value]!, style: sheetText(16, weight: FontWeight.w700, color: p.ink)),
                  Text(_meaning[value]!, style: sheetText(13, color: p.muted)),
                  Text('Shaded A only, answer is A and C: ${_example(value, const ['A'])} of 1', style: sheetText(13, color: p.muted)),
                ]),
              ),
              Icon(Icons.chevron_right, color: p.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The ways to score, each with its examples, for [title]: "Section 2" or "Question 12". [section] is the rule of a
/// question's section, to go back to. Null when closed without Done.
Future<String?> showHowToScoreSheet(BuildContext context, {required String title, required String current, String? section}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HowToScoreSheet(title: title, current: current, section: section),
    );

class _HowToScoreSheet extends StatefulWidget {
  const _HowToScoreSheet({required this.title, required this.current, required this.section});
  final String title, current;
  final String? section;

  @override
  State<_HowToScoreSheet> createState() => _HowToScoreSheetState();
}

class _HowToScoreSheetState extends State<_HowToScoreSheet> {
  late String _rule = widget.current;

  Widget _choice(String rule) {
    final p = context.palette, on = rule == _rule;
    Widget example(String what, List<String> shaded, [String unit = '']) => Row(spacing: 8, children: [
          Expanded(child: Text('Shaded $what', style: sheetText(14, color: p.ink))),
          Text('${_example(rule, shaded)}$unit', style: sheetText(14, weight: FontWeight.w800, color: p.ink)),
        ]);
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _rule = rule),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(10, 10, 14, 12),
            decoration: BoxDecoration(
              color: on ? p.soft : null,
              border: Border.all(color: on ? p.ink : p.outline),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
              Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 22, color: on ? p.ink : p.muted),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: [
                  Text(selectAllRules[rule]!, style: sheetText(16, weight: FontWeight.w800, color: p.ink)),
                  Text(_meaning[rule]!, style: sheetText(13, color: p.muted)),
                  const SizedBox(height: 2),
                  example('A, C', const ['A', 'C'], ' point'),
                  example('A only', const ['A']),
                  example('A, B', const ['A', 'B']),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('How to score', style: sheetText(18, weight: FontWeight.w800, color: p.ink)),
              Text(widget.title, style: sheetText(14, color: p.muted)),
            ]),
          ),
          IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
        Text('Examples: 1 point, right answers A and C', style: sheetText(14, weight: FontWeight.w700, color: p.ink)),
        for (final rule in selectAllRules.keys) _choice(rule),
        Row(children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: switch (widget.section) {
                final section? when _rule != section =>
                  TextButton(onPressed: () => setState(() => _rule = section), child: const Text('Reset to section')),
                _ => null,
              },
            ),
          ),
          FilledButton(onPressed: () => Navigator.pop(context, _rule), child: const Text('Done')),
        ]),
      ]),
    );
  }
}
