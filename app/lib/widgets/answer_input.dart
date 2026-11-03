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
