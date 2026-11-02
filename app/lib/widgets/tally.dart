import 'package:flutter/material.dart';

import 'bubble.dart';

/// One small bubble per sheet; scanned sheets are filled in.
class Tally extends StatelessWidget {
  const Tally({super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$done of $total',
      excludeSemantics: true,
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (var i = 0; i < total; i++)
            Bubble(state: i < done ? BubbleState.filled : BubbleState.empty, size: 14),
        ],
      ),
    );
  }
}
