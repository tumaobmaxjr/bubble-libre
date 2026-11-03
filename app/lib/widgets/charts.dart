import 'package:flutter/material.dart';

import '../data/stats.dart' as stats;
import '../theme.dart';

/// Score chart: one bar per 10-point band, 0-9 on the left to 90-100 on the right. Bands that end
/// at or below the pass mark are red. [passPercent] null hides the pass line.
class ScoreBands extends StatelessWidget {
  const ScoreBands({super.key, required this.bands, this.compact = false, this.passPercent = stats.passPercent});

  final List<int> bands;
  final bool compact;
  final double? passPercent;

  String get _label {
    final parts = [
      for (var i = 0; i < bands.length; i++)
        if (bands[i] > 0) '${i * 10} to ${i == 9 ? 100 : i * 10 + 9}%: ${bands[i] == 1 ? '1 student' : '${bands[i]} students'}'
    ];
    return 'Score chart: ${parts.isEmpty ? 'no scores yet' : parts.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pass = compact ? null : passPercent;
    final height = compact ? 28.0 : 72.0;
    final most = bands.fold(1, (a, b) => b > a ? b : a);
    return Semantics(
      label: _label,
      excludeSemantics: true,
      child: SizedBox(
        width: compact ? 56 : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: height,
              child: Stack(children: [
                Row(
                  spacing: compact ? 2 : 4,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < bands.length; i++)
                      Expanded(
                        child: Container(
                          // An empty band keeps a thin base mark so the scale stays readable.
                          height: bands[i] == 0 ? 2 : (height - 2) * bands[i] / most,
                          color: bands[i] == 0 ? p.rule : (i * 10 + 10 <= (passPercent ?? stats.passPercent) ? p.red : p.ink),
                        ),
                      ),
                  ],
                ),
                if (pass != null)
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: pass / 100,
                      child: Align(alignment: Alignment.centerRight, child: Container(width: 1.5, color: p.muted)),
                    ),
                  ),
              ]),
            ),
            if (pass != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('75% pass', style: sheetText(12, color: p.muted)),
              ),
          ],
        ),
      ),
    );
  }
}
