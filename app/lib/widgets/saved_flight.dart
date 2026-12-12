import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'board_icons.dart';

/// The sheet just saved (the straightened photo the app keeps), shown in the guide to be seen, then flying into the
/// counter: 1.3 s (capture-feel spec, 3),
/// camera colours. Decoration only: the Saved card says "saved", so a missing photo flies as the check disc alone.
/// [from] and [to] are rects in the flight's own coordinates; [to] is read every frame, as the counter may still move.
class SavedFlight extends StatefulWidget {
  const SavedFlight({super.key, required this.photo, required this.from, required this.to, this.onLand, required this.onDone});

  static const duration = Duration(milliseconds: 1300);
  final Uint8List? photo;
  final Rect from;
  final Rect Function() to;

  /// The sheet reached the number (1250 ms): time for its bump.
  final VoidCallback? onLand;
  final VoidCallback onDone;

  @override
  State<SavedFlight> createState() => _SavedFlightState();
}

class _SavedFlightState extends State<SavedFlight> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: SavedFlight.duration)
    ..addListener(_onTick)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();
  var _landed = false;

  void _onTick() {
    if (!_landed && _c.value * 1300 >= 1250) {
      _landed = true;
      widget.onLand?.call();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// [t] is the time in ms; 0 at 0 and 1 at [end].
  static double _span(double ms, double from, double to) => ((ms - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final ms = _c.value * 1300;
            final fly = Curves.easeInOutCubic.transform(_span(ms, 800, 1250));
            final target = widget.to();
            final aspect = widget.from.width / widget.from.height;
            final end = Rect.fromCenter(center: target.center, width: 28 * aspect, height: 28);
            final rect = Rect.lerp(widget.from, end, fly)!;
            final opacity = ms < 800
                ? _span(ms, 0, 150)
                : ms < 1250 ? 1 - .4 * fly : .6 * (1 - _span(ms, 1250, 1300));
            final pop = Curves.easeOutBack.transform(_span(ms, 0, 150));
            final disc = 48 * (0.6 + 0.4 * pop) * (rect.height / widget.from.height).clamp(0.3, 1.0);
            return Stack(key: const Key('saved-flight'), clipBehavior: Clip.none, children: [
              Positioned.fromRect(
                rect: rect,
                child: Opacity(
                  opacity: opacity,
                  child: Stack(fit: StackFit.expand, alignment: Alignment.center, children: [
                    if (widget.photo != null)
                      DecoratedBox(
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.memory(widget.photo!,
                                fit: BoxFit.cover, cacheWidth: 360, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                          ),
                        ),
                      ),
                    Center(child: _CheckDisc(disc)),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

/// The ink disc with a paper check: the board's "saved" mark.
class _CheckDisc extends StatelessWidget {
  const _CheckDisc(this.size, {this.onCamera = false});
  final double size;

  /// On the dark counter it is the paper disc with the ink check, as the board draws the tick.
  final bool onCamera;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: onCamera ? Palette.light.paper : Palette.light.ink),
        child: Center(
            child: onCamera
                ? BoardIcons.check(size: 14, color: Palette.light.ink, stroke: 3)
                : BoardIcons.check(size: size * .5, color: Palette.light.paper, stroke: 2.6)),
      );
}

/// The 22 dp check that stands in for the flight under reduced motion, inside the counter.
class SavedTick extends StatelessWidget {
  const SavedTick({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(right: 6),
        child: ExcludeSemantics(child: SizedBox(key: Key('saved-tick'), width: 22, height: 22, child: _CheckDisc(22, onCamera: true))),
      );
}
