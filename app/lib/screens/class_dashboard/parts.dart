import 'package:flutter/material.dart';

import '../../data/class_dashboard.dart';
import '../../data/db.dart';
import '../../theme.dart';
import '../../widgets/board_icons.dart';
import '../../widgets/page.dart' show largeText;
import '../../widgets/status_pill.dart';

/// What the dashboard needs of one quiz of the class.
typedef QuizEntry = ({int number, Quiz quiz, ClassQuizSummary summary, bool newerExists});

/// "Done", for a finished quiz.
class DonePill extends StatelessWidget {
  const DonePill({super.key});

  @override
  Widget build(BuildContext context) => const StatusChip(Status.done);
}

/// "32/40": scanned of the class. Half a disc, since it is not done.
class ProgressPill extends StatelessWidget {
  const ProgressPill(this.scanned, this.total, {super.key, this.typed = 0});

  /// [typed]: students whose result was typed, not scanned: the count stays scans, with them said after it.
  final int scanned, total, typed;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Scanning, $scanned of $total${typed > 0 ? ', $typed typed' : ''}',
        excludeSemantics: true,
        child: StatusPill('$scanned/$total${typed > 0 ? ' · $typed typed' : ''}', icon: BoardIcons.halfCircle),
      );
}

/// "3 to check".
Widget toCheckPill(int n) => Semantics(label: '$n to check', excludeSemantics: true, child: ToCheckPill(n, text: '$n to check'));

/// The pills of a quiz: Done or scanned of the class, and the sheets to check.
class QuizPills extends StatelessWidget {
  const QuizPills(this.e, {super.key, this.progress = true});

  final QuizEntry e;

  /// Show the scanned count when the quiz is neither Done nor has sheets to check.
  final bool progress;

  @override
  Widget build(BuildContext context) {
    final s = e.summary;
    return Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
      if (s.done(newerQuizExists: e.newerExists))
        const DonePill()
      else if (progress)
        ProgressPill(s.scanned, s.total, typed: s.withResult - s.scanned),
      if (s.toCheck > 0) toCheckPill(s.toCheck),
    ]);
  }
}

/// Passed, below pass, absent who count as 0, to check and not scanned, side by side. Zero segments take no room.
class StackedBar extends StatelessWidget {
  const StackedBar(this.summary, {super.key, required this.newerQuizExists, required this.height, required this.label});

  final bool newerQuizExists;

  final ClassQuizSummary summary;
  final double height;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = summary;
    final zeros = s.zeros(newerQuizExists: newerQuizExists);
    final parts = [(s.passed, p.passed), (s.below, p.red), (zeros, p.missed), (s.toCheck, p.needsYou), (s.notScanned - zeros, p.hairline)];
    return Semantics(
      label: label,
      image: true,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: parts.every((x) => x.$1 == 0)
              ? ColoredBox(color: p.hairline)
              : Row(spacing: 2, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (n, color) in parts)
                    if (n > 0) Expanded(flex: n, child: ColoredBox(color: color)),
                ]),
        ),
      ),
    );
  }
}

String barLabel(String name, ClassQuizSummary s, {required bool newerQuizExists}) {
  final zeros = s.zeros(newerQuizExists: newerQuizExists), absent = s.absent(newerQuizExists: newerQuizExists);
  final rest = zeros > 0 ? '$zeros absent, counted as 0' : absent > 0 ? '$absent absent' : '${s.notScanned} not scanned';
  return '$name: ${s.passed} passed, ${s.below} below pass'
      '${s.toCheck > 0 ? ', ${s.toCheck} to check' : ''}, $rest${s.marked > 0 ? ', ${s.marked} excused or exempt' : ''}';
}

/// The legend under the card's bar.
class BarLegend extends StatelessWidget {
  const BarLegend(this.summary, {super.key, required this.newerQuizExists});

  final ClassQuizSummary summary;

  /// Done says "absent" where a quiz still being scanned says "not scanned".
  final bool newerQuizExists;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = summary;
    Widget item(Color swatch, String n, String words, {Color? numberColor}) => ExcludeSemantics(
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: swatch, borderRadius: BorderRadius.circular(2))),
            Text.rich(
              TextSpan(children: [
                if (n.isNotEmpty) TextSpan(text: n, style: sheetText(12, weight: FontWeight.w700, color: numberColor ?? p.ink)),
                TextSpan(text: words),
              ]),
              style: sheetText(12, color: p.muted),
            ),
          ]),
        );
    final zeros = s.zeros(newerQuizExists: newerQuizExists);
    return Wrap(spacing: 12, runSpacing: 4, children: [
      item(p.passed, '${s.passed}', ' passed'),
      item(p.red, '${s.below}', ' below', numberColor: p.red),
      if (zeros > 0) item(p.missed, '$zeros', ' absent: counts as 0'),
      if (s.toCheck > 0) item(p.needsYou, '${s.toCheck}', ' to check'),
      if (s.notScanned > zeros)
        item(p.hairline, '', s.done(newerQuizExists: newerQuizExists) ? '${s.notScanned} absent' : '${s.notScanned} not scanned'),
      // no swatch: the bar has no part for them
      if (s.marked > 0) ExcludeSemantics(child: Text('${s.marked} excused or exempt', style: sheetText(12, color: p.muted))),
    ]);
  }
}

/// The dashboard's three tabs: soft stadium, 38 high tabs, 48 to tap. At big text a label may take two lines, at the
/// same size in all three (up to 1.3x), and the tabs grow with it.
class DashTabs extends StatelessWidget {
  const DashTabs({super.key, required this.labels, required this.current, required this.onPick});

  final List<String> labels;
  final int current;
  final ValueChanged<int> onPick;

  /// The text scale inside a tab: the user's, up to 1.3.
  static TextScaler _scaler(BuildContext context) {
    final s = MediaQuery.textScalerOf(context);
    return s.scale(10) > 13 ? const TextScaler.linear(1.3) : s;
  }

  /// The height of the row of tabs, with the 48 to tap.
  static double height(BuildContext context) =>
      largeText(context) ? 2 * _scaler(context).scale(14) * 1.3 + 20 : 48;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final big = largeText(context);
    final h = height(context);
    return SizedBox(
      height: h,
      child: Stack(alignment: Alignment.center, children: [
        Container(height: h - 2, decoration: ShapeDecoration(color: p.soft, shape: const StadiumBorder())),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(spacing: 4, children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  inMutuallyExclusiveGroup: true,
                  checked: i == current,
                  button: true,
                  label: labels[i],
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onPick(i),
                    child: SizedBox(
                      height: h,
                      child: Center(
                        child: Container(
                          height: big ? h - 10 : 38,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: i == current ? ShapeDecoration(color: p.ink, shape: const StadiumBorder()) : null,
                          child: MediaQuery(
                            data: MediaQuery.of(context).copyWith(textScaler: _scaler(context)),
                            child: Text(labels[i],
                                maxLines: big ? 2 : 1,
                                textAlign: TextAlign.center,
                                style: sheetText(14, weight: FontWeight.w700, color: i == current ? p.paper : p.ink)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// A 34 high chip (filter, sort or Show scores), 48 to tap. Selected is ink; otherwise outlined.
class DashChip extends StatelessWidget {
  const DashChip(this.label, {super.key, this.icon, this.selected = false, this.onTap, this.say, this.padding = 11, this.height = 34});

  final String label;
  final BoardIcon? icon;
  final bool selected;
  final VoidCallback? onTap;

  /// What a screen reader says, when the label alone is not enough.
  final String? say;
  final double padding;

  /// How high the chip is drawn; it is 48 to tap either way.
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = selected ? p.paper : p.ink;
    final chip = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: padding),
      decoration: ShapeDecoration(
        color: selected ? p.ink : null,
        shape: StadiumBorder(side: selected ? BorderSide.none : BorderSide(color: p.outline)),
      ),
      child: Center(
        widthFactor: 1,
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
          if (icon != null) icon!(size: 14, color: color),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: sheetText(13, weight: FontWeight.w700, color: color))),
        ]),
      ),
    );
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: say ?? label,
      excludeSemantics: true,
      child: onTap == null
          ? SizedBox(height: 48, child: Center(widthFactor: 1, child: chip))
          : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: SizedBox(height: 48, child: Center(widthFactor: 1, child: chip))),
    );
  }
}

/// A row of a tab that leads somewhere: a hairline under it, [gutter] each side.
class TabRow extends StatelessWidget {
  const TabRow({super.key, required this.onTap, required this.child, this.padding = 12});

  final VoidCallback onTap;
  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: EdgeInsets.symmetric(horizontal: gutter, vertical: padding),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.palette.hairline))),
        child: child,
      ),
    );
  }
}
