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

/// The kinds of answer input, as the check screen groups them.
String answerKind(Question q) => switch (q.answerType) {
      'options' || 'true_false' || 'ordinal_scale' => 'single',
      'multi_select' => 'multi',
      'ranking' => 'rank',
      _ when q.readRule == 'digit_columns' => 'digits',
      _ => 'text',
    };

/// One question answered as on the sheet: its bubbles, a ranking, or a box for a number or words. [value] is what the
/// sheet would read (a label, a list of labels, a ranking, digits, or a list of words); null is blank.
class AnswerInput extends StatefulWidget {
  const AnswerInput({super.key, required this.question, required this.value, required this.onChanged});

  final Question question;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  State<AnswerInput> createState() => _AnswerInputState();
}

class _AnswerInputState extends State<AnswerInput> {
  late final _text = TextEditingController(text: switch (widget.value) { final List l => l.join(', '), final v? => '$v', _ => '' });

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question, v = widget.value;
    switch (answerKind(q)) {
      case 'rank':
        final order = rankingOrder(q, v);
        // only a whole ranking is an answer
        return RankingInput(question: q, order: order, onChanged: (o) => widget.onChanged(o.contains(null) ? null : o));
      case 'digits' || 'text':
        final digits = answerKind(q) == 'digits';
        return TextField(
          controller: _text,
          decoration: InputDecoration(labelText: 'Answer to ${q.label}', helperText: digits ? null : 'Separate with commas'),
          keyboardType: digits && q.answerType == 'numerical' ? TextInputType.number : null,
          inputFormatters: digits ? digitColumnsFormatters(q) : null,
          onChanged: (t) => widget.onChanged(digits
              ? (fitsDigitColumns(q, t) ? t : null)
              : t.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList().nullIfEmpty),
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
                if (!multi) return widget.onChanged(label);
                final l = [...(v as List? ?? const [])];
                l.contains(label) ? l.remove(label) : l.add(label);
                widget.onChanged(l.isEmpty ? null : (l..sort()));
              },
            ),
        ]);
    }
  }
}

extension on List<String> {
  List<String>? get nullIfEmpty => isEmpty ? null : this;
}
