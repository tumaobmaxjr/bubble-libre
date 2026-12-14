import 'package:flutter/material.dart';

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
            width: 44,
            child: Text(pointsText(points), textAlign: TextAlign.center, style: sheetText(17, weight: FontWeight.w800, color: context.palette.ink))),
        StepButton(icon: Icons.add, label: 'More points$what', onPressed: points < 100 ? () => onChanged(points + 0.5) : null),
      ]);
}

/// The way to score a select-all item or section, and the warning its loose choice needs. Null [onChanged]: shown, not changeable.
class HowToScore extends StatelessWidget {
  const HowToScore({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: [
        DropdownButton<String>(
          isExpanded: true,
          value: value,
          onChanged: onChanged == null ? null : (v) => onChanged!(v!),
          items: [for (final MapEntry(:key, :value) in selectAllRules.entries) DropdownMenuItem(value: key, child: Text(value))],
        ),
        if (value == 'partial_right') Text('Shading every letter gets full points.', style: sheetText(13, color: context.palette.muted)),
      ]);
}

/// How a select-all item scores, from the answer key's ⋯. Null when closed without Done.
Future<String?> showHowToScoreSheet(BuildContext context, {required String item, required String current, required String section}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HowToScoreSheet(item: item, current: current, section: section),
    );

class _HowToScoreSheet extends StatefulWidget {
  const _HowToScoreSheet({required this.item, required this.current, required this.section});
  final String item, current, section;

  @override
  State<_HowToScoreSheet> createState() => _HowToScoreSheetState();
}

class _HowToScoreSheetState extends State<_HowToScoreSheet> {
  late String _rule = widget.current;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        Row(children: [
          Expanded(child: Text('Question ${widget.item}', style: sheetText(18, weight: FontWeight.w800, color: p.ink))),
          IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
        Text('How to score', style: sheetText(15, weight: FontWeight.w700, color: p.ink)),
        HowToScore(value: _rule, onChanged: (v) => setState(() => _rule = v)),
        Row(children: [
          if (_rule != widget.section)
            TextButton(onPressed: () => setState(() => _rule = widget.section), child: const Text('Reset to section')),
          const Spacer(),
          FilledButton(onPressed: () => Navigator.pop(context, _rule), child: const Text('Done')),
        ]),
      ]),
    );
  }
}
