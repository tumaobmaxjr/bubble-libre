import 'package:flutter/material.dart';

import '../sheet/template.dart';
import '../theme.dart';
import 'quiz_form.dart' show StepButton;

/// How one item scores: its points, its rule (`exact`, `everyone` or a select-all rule) and, for a choose-one item,
/// the letters accepted besides the key's.
typedef ItemScoring = ({double points, String scoring, List<String> alsoAccept});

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

/// The item sheet of the answer key. Null when closed without Done.
Future<ItemScoring?> showItemScoringSheet(BuildContext context,
        {required Question q, required Object? answer, required ItemScoring current, required ItemScoring section}) =>
    showModalBottomSheet<ItemScoring>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ItemScoringSheet(q: q, answer: answer, current: current, section: section),
    );

class _ItemScoringSheet extends StatefulWidget {
  const _ItemScoringSheet({required this.q, required this.answer, required this.current, required this.section});
  final Question q;
  final Object? answer;
  final ItemScoring current, section;

  @override
  State<_ItemScoringSheet> createState() => _ItemScoringSheetState();
}

class _ItemScoringSheetState extends State<_ItemScoringSheet> {
  late double _points = widget.current.points;
  late String _scoring = widget.current.scoring;
  late final _also = [...widget.current.alsoAccept];
  late final _multi = widget.q.answerType == 'multi_select';
  late final _chooseOne = widget.q.answerType == 'options';

  /// A select-all item keeps its rule under Everyone, so unticking it brings the rule back.
  late String _rule = _scoring == 'everyone' ? (_multi ? widget.section.scoring : 'exact') : _scoring;

  bool get _overridden => _points != widget.section.points || (_multi && _rule != widget.section.scoring);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final everyone = _scoring == 'everyone';
    Widget label(String text) => Text(text, style: sheetText(15, weight: FontWeight.w700, color: p.ink));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        Row(children: [
          Expanded(child: Text('Item ${widget.q.label.replaceAll('.', '')}', style: sheetText(18, weight: FontWeight.w800, color: p.ink))),
          IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
        Row(children: [
          Expanded(child: label('Points')),
          PointsStepper(points: _points, onChanged: (v) => setState(() => _points = v)),
        ]),
        if (_chooseOne)
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
            label('Also accept'),
            Wrap(spacing: 6, children: [
              for (final l in widget.q.colLabels)
                Semantics(
                  label: 'Also accept $l',
                  excludeSemantics: true,
                  child: FilterChip(
                    label: Text(l),
                    selected: _also.contains(l),
                    // the key's own letter is always right; it cannot be an extra
                    onSelected: l == widget.answer ? null : (on) => setState(() => on ? (_also..add(l)..sort()) : _also.remove(l)),
                  ),
                ),
            ]),
          ]),
        if (_multi) ...[
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: [
            label('How to score'),
            HowToScore(value: _rule, onChanged: everyone ? null : (v) => setState(() => _rule = _scoring = v)),
          ]),
        ],
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: everyone,
          title: Text('Everyone gets the point', style: sheetText(15, color: p.ink)),
          onChanged: (on) => setState(() => _scoring = on! ? 'everyone' : _rule),
        ),
        Row(children: [
          if (_overridden)
            TextButton(
              onPressed: () => setState(() {
                _points = widget.section.points;
                if (_multi) _rule = widget.section.scoring;
                if (!everyone) _scoring = _rule;
              }),
              child: const Text('Reset to section'),
            ),
          const Spacer(),
          FilledButton(
            onPressed: () => Navigator.pop(context, (points: _points, scoring: _scoring, alsoAccept: [..._also])),
            child: const Text('Done'),
          ),
        ]),
      ]),
    );
  }
}
