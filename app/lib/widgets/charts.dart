import 'package:flutter/material.dart';

import '../data/quiz_data.dart' show fmtNum;
import '../data/stats.dart' as stats;
import '../theme.dart';

/// A class's average, red below the pass mark. Floored there: 69.57 must not read "70%" in red at a 70 mark.
class AverageText extends StatelessWidget {
  const AverageText(this.average, {super.key, required this.passPercent});

  final double average;
  final int passPercent;

  @override
  Widget build(BuildContext context) {
    final below = average < passPercent;
    final shown = below ? average.floor() : average.round();
    return Text('$shown%',
        semanticsLabel: 'Average $shown percent${below ? ', below the pass mark' : ''}',
        style: sheetText(20, weight: FontWeight.w800, color: below ? context.palette.red : context.palette.ink));
  }
}

/// Score chart: one bar per 10-point band, 0-9 on the left to 90-100 on the right. A band is red when
/// every score it holds is below [passPercent].
class ScoreBands extends StatelessWidget {
  const ScoreBands({super.key, required this.bands, required this.passPercent});

  final List<int> bands;
  final int passPercent;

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
    const height = 120.0;
    final most = bands.fold(1, (a, b) => b > a ? b : a);
    return Semantics(
      label: _label,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: height,
            child: Stack(children: [
              Row(
                spacing: 4,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < bands.length; i++)
                    Expanded(
                      child: Container(
                        // An empty band keeps a thin base mark so the scale stays readable.
                        height: bands[i] == 0 ? 2 : (height - 2) * bands[i] / most,
                        color: bands[i] == 0 ? p.hairline : (i < 9 && i * 10 + 10 <= passPercent ? p.red : p.ink),
                      ),
                    ),
                ],
              ),
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: passPercent / 100,
                  child: Align(alignment: Alignment.centerRight, child: Container(width: 1.5, color: p.muted)),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('$passPercent% pass', style: sheetText(12, color: p.muted)),
          ),
        ],
      ),
    );
  }
}

/// How a class did: the class average set large, the score chart, passed, highest and lowest.
class ClassSummary extends StatelessWidget {
  const ClassSummary(this.st, {super.key, required this.passPercent});

  final stats.ClassStats st;
  final int passPercent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${st.mps!.round()}%', style: sheetText(72, weight: FontWeight.w800).copyWith(height: 1.05, letterSpacing: -1)),
        Text('Class average (MPS)', style: sheetText(14, color: context.palette.muted)),
        const SizedBox(height: 16),
        ScoreBands(bands: st.bands, passPercent: passPercent),
        const SizedBox(height: 12),
        Wrap(spacing: 18, runSpacing: 4, children: [
          for (final t in ['${st.passed} passed', '${fmtNum(st.highest!)} highest', '${fmtNum(st.lowest!)} lowest'])
            Text(t, style: sheetText(15, weight: FontWeight.w700)),
        ]),
      ]),
    );
  }
}
