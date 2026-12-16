import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

/// The bar stays up at least this long, so the teacher sees that something happened.
const progressMinimum = Duration(milliseconds: 500);

/// Runs [work] behind a scrim the teacher cannot dismiss, so nothing else can be reached meanwhile. A bar runs in the
/// middle of the screen over [label], for at least [progressMinimum]; [value] (0 to 1) fills it when the work knows
/// its size.
Future<T> withProgress<T>(NavigatorState navigator, String label, Future<T> Function() work, {ValueListenable<double>? value}) async {
  final route = PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: false,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, _, _) => PopScope(canPop: false, child: _Progress(label: label, value: value)),
  );
  unawaited(navigator.push(route));
  await Future<void>.delayed(const Duration(milliseconds: 32)); // a PDF keeps the screen from drawing: draw the bar first
  final seen = Future<void>.delayed(progressMinimum);
  try {
    return await work();
  } finally {
    await seen;
    if (route.isActive) navigator.removeRoute(route);
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.label, this.value});
  final String label;
  final ValueListenable<double>? value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true, // the label once, not again from the card's text
      child: Material(
        color: Colors.black38,
        child: Center(
          child: Container(
            width: 264,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(16)),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
              Text(label, textAlign: TextAlign.center, style: sheetText(16, weight: FontWeight.w700, color: p.ink)),
              if (value case final v?)
                ValueListenableBuilder<double>(valueListenable: v, builder: (_, v, _) => ProgressBar(value: v))
              else
                const ProgressBar(),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A rounded bar: running while [value] is null, filled to [value] otherwise.
/// With reduced motion an unknown wait shows a still, full bar instead of a running one.
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, this.value});
  final double? value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = value == null && MediaQuery.disableAnimationsOf(context);
    return LinearProgressIndicator(
        value: still ? 1 : value, minHeight: 8, borderRadius: BorderRadius.circular(4), color: p.ink, backgroundColor: p.hairline);
  }
}
