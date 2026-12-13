import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sheet/template.dart';
import '../theme.dart';
import 'bubble.dart';

/// A number or code typed in: only the sheet's characters, at most one per column.
List<TextInputFormatter> digitColumnsFormatters(Question q) => [
  FilteringTextInputFormatter.allow(RegExp(q.rowLabels.map(RegExp.escape).join('|'))),
  LengthLimitingTextInputFormatter(q.colLabels.length),
];

/// True when [text] could be written on the sheet's columns for [q].
bool fitsDigitColumns(Question q, String text) =>
    text.isNotEmpty && text.length <= q.colLabels.length && text.split('').every(q.rowLabels.contains);

/// The item at each position of a ranking, null while unplaced; [v] is kept only when it is a
/// (partial) ranking of [q]'s items.
List<String?> rankingOrder(Question q, Object? v) {
  final items = q.rowLabels;
  if (v is List && v.length == items.length && v.every((x) => x == null || items.contains(x))) {
    return List<String?>.from(v);
  }
  return List.filled(items.length, null);
}

/// A ranking chosen like on the sheet: a row of position bubbles per item. A tap puts the item at
/// that position, taking it from whichever item held it, so the order never repeats an item.
class RankingInput extends StatelessWidget {
  const RankingInput({super.key, required this.question, required this.order, required this.onChanged});

  final Question question;
  final List<String?> order;
  final ValueChanged<List<String?>> onChanged;

  @override
  Widget build(BuildContext context) {
    final q = question;
    return Column(
      children: [
        for (final item in q.rowLabels)
          Row(
            children: [
              Expanded(child: Text(item, style: sheetText(15))),
              for (var c = 0; c < q.colLabels.length; c++)
                Bubble(
                  key: ValueKey('rank-${q.id}-$item-${q.colLabels[c]}'),
                  label: q.colLabels[c],
                  state: order[c] == item ? BubbleState.filled : BubbleState.empty,
                  onTap: () => onChanged([
                    for (var i = 0; i < order.length; i++) i == c ? item : (order[i] == item ? null : order[i]),
                  ]),
                ),
            ],
          ),
      ],
    );
  }
}

/// The kinds of answer input: single, multi, rank, digits or text.
String answerKind(Question q) => switch (q.answerType) {
      'options' || 'true_false' || 'ordinal_scale' => 'single',
      'multi_select' => 'multi',
      'ranking' => 'rank',
      _ when q.readRule == 'digit_columns' => 'digits',
      _ => 'text',
    };

/// What a screen holding [v] from an [AnswerInput] saves for [q]: a ranking not fully placed, digits that do not fit the
/// columns, empty words or an empty choice are blank (null). Text becomes a list of words.
Object? settledAnswer(Question q, Object? v) => switch (answerKind(q)) {
      'rank' => rankingOrder(q, v).contains(null) ? null : rankingOrder(q, v),
      'digits' => v is String && fitsDigitColumns(q, v) ? v : null,
      'text' => switch (v) {
          final String t => [for (final x in t.split(',')) if (x.trim().isNotEmpty) x.trim()],
          final List l => l,
          _ => <Object?>[],
        }.nullIfEmpty,
      'multi' => v is List && v.isNotEmpty ? v : null,
      _ => v,
    };

/// One question answered as on the sheet: its bubbles, a ranking, or a box for a number or words, the one input for the
/// check screen and Type answers. [value] is what the screen holds: a label, a list of labels, a (partly placed) ranking, or
/// the text typed so far; null is blank. [onChanged] gets that held value, to give to [settledAnswer] when saving.
/// A text box uses [controller] if given.
class AnswerInput extends StatefulWidget {
  const AnswerInput({super.key, required this.question, required this.value, required this.onChanged, this.controller, this.clearable = false});

  final Question question;
  final Object? value;
  final ValueChanged<Object?> onChanged;
  final TextEditingController? controller;

  /// A second tap on the chosen bubble clears it: for typing answers, where blank is allowed. Not for the check screen, whose
  /// engine suggestion is confirmed by tapping it.
  final bool clearable;

  @override
  State<AnswerInput> createState() => _AnswerInputState();
}

class _AnswerInputState extends State<AnswerInput> {
  late final _own = widget.controller == null ? TextEditingController(text: switch (widget.value) { final List l => l.join(', '), final v? => '$v', _ => '' }) : null;
  TextEditingController get _text => widget.controller ?? _own!;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question, v = widget.value;
    switch (answerKind(q)) {
      case 'rank':
        return Padding(
          padding: const EdgeInsets.only(left: 2),
          child: RankingInput(question: q, order: rankingOrder(q, v), onChanged: widget.onChanged),
        );
      case 'digits' || 'text':
        final digits = answerKind(q) == 'digits';
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: TextField(
            controller: _text,
            decoration: InputDecoration(labelText: 'Answer', helperText: digits ? null : 'Separate with commas'),
            keyboardType: digits && q.answerType == 'numerical' ? TextInputType.number : null,
            inputFormatters: digits ? digitColumnsFormatters(q) : null,
            onChanged: widget.onChanged,
          ),
        );
      default:
        final multi = answerKind(q) == 'multi';
        return Wrap(children: [
          for (final label in q.colLabels)
            Bubble(
              key: ValueKey('ans-${q.id}-$label'),
              label: label,
              size: 44,
              state: (v is List ? v.contains(label) : v == label) ? BubbleState.filled : BubbleState.empty,
              onTap: () {
                if (!multi) return widget.onChanged(widget.clearable && v == label ? null : label);
                final l = [...(v as List? ?? const [])];
                l.contains(label) ? l.remove(label) : l.add(label);
                widget.onChanged(l.isEmpty ? null : (l..sort()));
              },
            ),
        ]);
    }
  }
}

extension on List<Object?> {
  List<Object?>? get nullIfEmpty => isEmpty ? null : this;
}
