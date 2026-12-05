import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/capture.dart';
import '../engine/phone/capture_gate.dart';
import '../theme.dart';
import 'board_icons.dart';

/// What sits on the camera picture: the top row's buttons and pill.
const cameraScrim = Color(0xB80D0F10);

/// The camera picture (always dark, whatever the theme) with a back button or [leading], an optional [top]
/// widget, a message card or the auto-capture hint, and below it a bar: torch, shutter, [trailing].
class CameraPane extends StatefulWidget {
  const CameraPane({
    super.key,
    required this.source,
    required this.onShutter,
    this.busy = false,
    this.banner,
    this.leading,
    this.top,
    this.card,
    this.trailing,
    this.guide,
  });

  final Future<CaptureSource> source;
  final VoidCallback onShutter;
  final bool busy;

  /// A message from the last capture, e.g. the engine's reason for refusing the photo.
  final String? banner;

  /// Replaces the back button.
  final Widget? leading;

  /// Beside the back button, in the top row.
  final Widget? top;

  /// Above the bottom bar; replaces [banner] and the hint.
  final Widget? card;

  /// Right of the shutter, e.g. a Done button.
  final Widget? trailing;

  /// Width over height of the cut sheet being scanned; null when the quiz is not known, for a neutral guide.
  final double? guide;

  @override
  State<CameraPane> createState() => _CameraPaneState();
}

class _CameraPaneState extends State<CameraPane> {
  var _torch = false, _switching = false;
  CaptureSource? _source;

  @override
  void dispose() {
    if (_torch) _source?.setTorch(false).ignore(); // the light must not outlive the screen
    super.dispose();
  }

  Future<void> _toggleTorch(CaptureSource source) async {
    if (_switching) return;
    _switching = true;
    final want = !_torch;
    final ok = await source.setTorch(want).catchError((_) => false);
    _switching = false;
    if (mounted && ok) setState(() => _torch = want);
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: cameraBlack,
      child: FutureBuilder(
        future: widget.source,
        builder: (context, snap) {
          final source = _source = snap.data;
          return Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (source != null) source.preview(),
                    // The guide fills the box between the top row and the hint; the pane clips its dim to the camera.
                    ClipRect(
                      child: SafeArea(
                        bottom: false,
                        child: CustomMultiChildLayout(
                          delegate: _CameraLayout(),
                          children: [
                            // a picture only: capture never looks at it
                            LayoutId(id: _Slot.guide, child: ExcludeSemantics(child: _Guide(widget.guide))),
                            // never shown: the room the tallest hints take, so no hint ever covers the guide
                            LayoutId(
                              id: _Slot.hint,
                              // as big as the biggest child; it shows only the first, an empty box
                              child: IndexedStack(children: [const SizedBox.shrink(), const _HintPill(CaptureGate.taken), const _HintPill(CaptureGate.ready)]),
                            ),
                            LayoutId(
                              id: _Slot.row,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start, // the X stays level with the counter when "1 moved" sits under it
                                  spacing: 8,
                                  children: [
                                    widget.leading ?? (Navigator.canPop(context) ? const BackButton(color: Colors.white) : const SizedBox.shrink()),
                                    if (widget.top != null) Expanded(child: widget.top!) else const Spacer(),
                                  ],
                                ),
                              ),
                            ),
                          // a tall card (big text, a short phone) scrolls, so its buttons can always be reached
                          LayoutId(
                            id: _Slot.body,
                            child: SingleChildScrollView(
                              reverse: true,
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                              child: Column(children: [
                          Padding(
                            padding: EdgeInsets.zero,
                            child: widget.card ??
                                (widget.banner != null
                                    ? Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration:
                                            BoxDecoration(color: context.palette.paper, borderRadius: BorderRadius.circular(14)),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          spacing: 10,
                                          children: [
                                            BoardIcons.warning(size: 24, color: context.palette.ink),
                                            Expanded(child: Text(widget.banner!, style: sheetText(15))),
                                          ],
                                        ),
                                      )
                                    : StreamBuilder(
                                        stream: source?.hints,
                                        builder: (context, hint) => _HintPill(snap.hasError
                                            ? "The camera didn't open. Check that this app may use the camera in your phone's settings, then try again."
                                            : hint.data ?? 'Hold the phone over the sheet'),
                                      )),
                          ),
                              ]),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                  ],
                ),
              ),
              // 152 high with the system inset inside it, as the board draws the bar
              Container(
                  height: 152,
                  padding: EdgeInsets.fromLTRB(24, 0, 24, math.max(20, MediaQuery.paddingOf(context).bottom)),
                  // space-between, as the board draws it: a wide "to check" pill nudges the shutter left
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Torch',
                        style: IconButton.styleFrom(
                          fixedSize: const Size(52, 52),
                          backgroundColor: _torch ? const Color(0xFF4A4E52) : const Color(0xFF23262A),
                          disabledBackgroundColor: const Color(0xFF23262A),
                        ),
                        color: Colors.white,
                        icon: BoardIcons.torch(size: 22),
                        onPressed: source == null ? null : () => _toggleTorch(source),
                      ),
                      Semantics(
                        button: true,
                        child: Tooltip(
                          message: 'Scan sheet',
                          child: InkResponse(
                            onTap: snap.hasData && !widget.busy ? widget.onShutter : null,
                            radius: 40,
                            child: Container(
                              width: 84, // 66 solid, a 5 dark gap, a 4 ring
                              height: 84,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 4),
                              ),
                              padding: const EdgeInsets.all(5),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: widget.busy ? Colors.white54 : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // at big text a wide pill shrinks rather than push the shutter off
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 52),
                          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: widget.trailing),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

enum _Slot { guide, hint, row, body }

/// The top row, and under it the body (a card or the hint). The guide's box is 16 from the sides; at least 72 from
/// the top and 8 under the row, which grows when "1 moved" shows; and at least 64 from the foot and 8 over the tallest
/// hint, so the pills never cover it on a small phone or with big text.
class _CameraLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final row = layoutChild(_Slot.row, BoxConstraints.tightFor(width: size.width)).height; // unbounded height, as in a Column
    final hint = layoutChild(_Slot.hint, BoxConstraints(maxWidth: math.max(0, size.width - 32))).height;
    final top = math.max(72.0, row + 8), bottom = math.max(64.0, hint + 24 + 8);
    layoutChild(_Slot.guide, BoxConstraints.tight(Size(math.max(0, size.width - 32), math.max(0, size.height - top - bottom))));
    positionChild(_Slot.guide, Offset(16, top));
    layoutChild(_Slot.body, BoxConstraints.tight(Size(size.width, math.max(0, size.height - row))));
    positionChild(_Slot.body, Offset(0, row));
  }

  @override
  bool shouldRelayout(_CameraLayout old) => false;
}

/// With an [aspect], the outline of a sheet of that shape, its four corner squares, and the camera outside it
/// dimmed. Without, four corner brackets that promise no shape. Camera colours, so the same in both themes.
class _Guide extends StatelessWidget {
  const _Guide(this.aspect);
  final double? aspect;

  static const _key = Key('sheet-guide');

  /// One child in each corner, [inset] in from both edges.
  static List<Widget> _corners(double inset, Widget Function(Alignment) child) => [
        for (final a in const [Alignment.topLeft, Alignment.topRight, Alignment.bottomLeft, Alignment.bottomRight])
          Align(alignment: a, child: Padding(padding: EdgeInsets.all(inset), child: child(a))),
      ];

  @override
  Widget build(BuildContext context) {
    final ratio = aspect;
    if (ratio == null) {
      const arm = BorderSide(color: Color(0xD9FFFFFF), width: 3);
      const round = Radius.circular(10);
      return Stack(
        key: _key,
        fit: StackFit.expand,
        children: _corners(0, (a) {
          final top = a.y < 0, left = a.x < 0;
          return Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              border: Border(
                top: top ? arm : BorderSide.none,
                bottom: top ? BorderSide.none : arm,
                left: left ? arm : BorderSide.none,
                right: left ? BorderSide.none : arm,
              ),
              borderRadius: BorderRadius.only(
                topLeft: top && left ? round : Radius.zero,
                topRight: top && !left ? round : Radius.zero,
                bottomLeft: !top && left ? round : Radius.zero,
                bottomRight: !top && !left ? round : Radius.zero,
              ),
            ),
          );
        }),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: CustomPaint(
          key: _key,
          painter: const _DimOutside(),
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: const Color(0xBFFFFFFF), width: 2), borderRadius: BorderRadius.circular(8)),
            child: Stack(
              fit: StackFit.expand,
              // the sheet's corner squares, which the hint asks for
              children: _corners(8, (_) => Container(width: 16, height: 16, decoration: BoxDecoration(color: const Color(0xD9FFFFFF), borderRadius: BorderRadius.circular(2)))),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dims everything around the guide by 28%; the pane clips it to the camera.
class _DimOutside extends CustomPainter {
  const _DimOutside();

  @override
  void paint(Canvas canvas, Size size) {
    final sheet = Offset.zero & size;
    canvas.drawDRRect(RRect.fromRectAndRadius(sheet.inflate(2000), Radius.zero), RRect.fromRectAndRadius(sheet, const Radius.circular(8)),
        Paint()..color = const Color(0x47000000));
  }

  @override
  bool shouldRepaint(_DimOutside old) => false;
}

/// The auto-capture hint. After a photo it has two looks of its own: lift (dark, with an arrow) and ready
/// (the only light pill on the camera, read out). Camera colours, so the same in both themes.
class _HintPill extends StatelessWidget {
  const _HintPill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final ready = text == CaptureGate.ready;
    final colour = ready ? Palette.light.ink : Colors.white;
    final words = Text(text, textAlign: TextAlign.center, textWidthBasis: TextWidthBasis.longestLine, style: sheetText(ready ? 16 : 15, weight: ready ? FontWeight.w800 : FontWeight.w700, color: colour));
    final glyph = ready ? BoardIcons.circleCheck(size: 20, color: colour, stroke: 2.2) : text == CaptureGate.taken ? BoardIcons.lift(size: 18, color: colour, stroke: 2.2) : null;
    final pill = Container(
      constraints: const BoxConstraints(maxWidth: 320), // the board's
      padding: EdgeInsets.symmetric(horizontal: ready ? 16 : 14, vertical: ready ? 10 : 8),
      decoration: BoxDecoration(color: ready ? Palette.light.paper : Colors.black54, borderRadius: BorderRadius.circular(ready ? 22 : 20)),
      child: glyph == null
          ? words
          : Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [ExcludeSemantics(child: glyph), Flexible(child: words)]),
    );
    // only ready is announced: reading out every hint would chatter
    return ready ? Semantics(container: true, liveRegion: true, child: pill) : pill;
  }
}
