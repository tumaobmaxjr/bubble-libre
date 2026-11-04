import 'package:flutter/material.dart';

import '../data/quiz_data.dart' show plural;
import '../theme.dart';

/// A percent to show. Floored below the mark: 69.57 must not read "70%" at a 70 mark.
int shownPercent(double percent, int passPercent) => percent < passPercent ? percent.floor() : percent.round();

/// A class's average, red below the pass mark.
class AverageText extends StatelessWidget {
  const AverageText(this.average, {super.key, required this.passPercent, this.size = 20});

  final double average;
  final int passPercent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final below = average < passPercent;
    final shown = shownPercent(average, passPercent);
    return Text('$shown%',
        semanticsLabel: 'Average $shown percent${below ? ', below the pass mark' : ''}',
        style: sheetText(size, weight: FontWeight.w800, color: below ? context.palette.red : context.palette.ink));
  }
}

/// Score distribution over the five [bands] of Results, whatever the pass mark. A band is red when every
/// score it holds is below [passPercent]; the line stands at the real percent on this uneven scale.
class ScoreBands extends StatelessWidget {
  const ScoreBands({super.key, required this.bands, required this.passPercent});

  final List<int> bands;
  final int passPercent;

  static const _labels = ['<50', '50–69', '70–79', '80–89', '90+'];
  static const _edges = [0, 50, 70, 80, 90, 100];

  String get _label =>
      'Score distribution out of ${plural(bands.fold(0, (a, b) => a + b), 'student')}: ${bands[0]} below 50 percent, '
      '${bands[1]} from 50 to 69, ${bands[2]} from 70 to 79, ${bands[3]} from 80 to 89, ${bands[4]} from 90 to 100';

  /// Where [passPercent] falls across the chart, 0 to 1: each band is a fifth of it.
  double get _line {
    final i = _edges.lastIndexWhere((e) => e <= passPercent).clamp(0, _labels.length - 1);
    return (i + (passPercent - _edges[i]) / (_edges[i + 1] - _edges[i])) / _labels.length;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const height = 74.0;
    final most = bands.fold(1, (a, b) => b > a ? b : a);
    final heading = sheetText(14, weight: FontWeight.w700, color: p.muted);
    return Semantics(
      label: _label,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(alignment: WrapAlignment.spaceBetween, children: [
            Text('Score distribution', style: heading),
            Text('Pass mark $passPercent%', style: heading),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            height: height,
            child: Stack(children: [
              Row(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < bands.length; i++)
                    Expanded(
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        child: Container(
                          // An empty band keeps a thin base mark so the scale stays readable.
                          height: bands[i] == 0 ? 2 : (height - 2) * bands[i] / most,
                          color: bands[i] == 0 ? p.hairline : (i < 4 && _edges[i + 1] <= passPercent ? p.red : p.ink),
                        ),
                      ),
                    ),
                ],
              ),
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: _line,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(key: const ValueKey('pass-line'), width: 1.5, color: p.muted),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Row(spacing: 8, children: [
            for (var i = 0; i < bands.length; i++)
              Expanded(
                child: Text('${_labels[i]}\n${bands[i]}', textAlign: TextAlign.center, style: sheetText(11, color: p.muted)),
              ),
          ]),
        ],
      ),
    );
  }
}
