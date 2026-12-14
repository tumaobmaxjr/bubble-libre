import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

/// Waits shorter than this show nothing, so quick work never flashes.
const progressDelay = Duration(milliseconds: 300);

/// Runs [work] behind a scrim the teacher cannot dismiss, so nothing else can be reached meanwhile. After
/// [progressDelay] a thin bar runs along the top with [label] in the middle; [value] (0 to 1) fills the bar when the
/// work knows its size.
Future<T> withProgress<T>(NavigatorState navigator, String label, Future<T> Function() work, {ValueListenable<double>? value}) async {
  // Pushed at once, as the old dialog was, so taps are blocked and later routes stack above it; it only shows after
  // [progressDelay].
  final route = PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: false,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, _, _) => PopScope(canPop: false, child: _Progress(label: label, value: value)),
  );
  unawaited(navigator.push(route));
  try {
    return await work();
  } finally {
    if (route.isActive) navigator.removeRoute(route);
  }
}

class _Progress extends StatefulWidget {
  const _Progress({required this.label, this.value});
  final String label;
  final ValueListenable<double>? value;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  late final Timer _timer;
  var _shown = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(progressDelay, () => setState(() => _shown = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.expand(); // blocks taps, shows nothing
    final p = context.palette;
    final bar = widget.value == null
        ? const TopProgressBar()
        : ValueListenableBuilder<double>(valueListenable: widget.value!, builder: (_, v, _) => TopProgressBar(value: v));
    return Semantics(
      liveRegion: true,
      label: widget.label,
      excludeSemantics: true, // the label once, not again from the pill's text
      child: ColoredBox(
        color: Colors.black26,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(children: [
            SafeArea(bottom: false, child: Align(alignment: Alignment.topCenter, child: bar)),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: ShapeDecoration(color: p.paper, shape: const StadiumBorder()),
                child: Text(widget.label, style: sheetText(14, weight: FontWeight.w600, color: p.ink)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The thin bar along the top of the screen: running while [value] is null, filled to [value] otherwise.
/// With reduced motion an unknown wait shows a still, full bar instead of a running one.
class TopProgressBar extends StatelessWidget {
  const TopProgressBar({super.key, this.value});
  final double? value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = value == null && MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: 3,
      child: LinearProgressIndicator(value: still ? 1 : value, minHeight: 3, color: p.ink, backgroundColor: p.hairline),
    );
  }
}
