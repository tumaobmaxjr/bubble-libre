import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/capture.dart';
import '../engine/phone/capture_gate.dart';
import '../sheet/template.dart';
import '../theme.dart';
import 'board_icons.dart';
import 'found_corners.dart';

/// The photo picker failed (a second picker, or a photo that can't be downloaded).
const pickFailed = "Couldn't open that photo. Pick it again, or take a photo instead.";

/// A read corner on the guide: green, and thicker than an unread one, so the colour is never the only sign.
const foundGreen = Color(0xFF5EE39A);

/// What sits on the camera picture: the top row's buttons and pill.
const cameraScrim = Color(0xB80D0F10);

/// The camera picture (always dark, whatever the theme) with a back button or [leading], an optional [top]
/// widget, a message card or the auto-capture hint, and below it a bar: shutter, [trailing].
class CameraPane extends StatefulWidget {
  const CameraPane({
    super.key,
    required this.source,
    required this.onShutter,
    required this.onRetry,
    this.busy = false,
    this.banner,
    this.leading,
    this.top,
    this.card,
    this.trailing,
    this.guide,
    this.flight,
    this.onPickPhoto,
    this.frozen,
    this.frozenFit = BoxFit.cover,
  });

  final Future<CaptureSource> source;
  final VoidCallback onShutter;

  /// Left of the shutter: read a sheet photo already on the phone. Null hides the button.
  final VoidCallback? onPickPhoto;

  /// The photo being read: it covers the camera, with "Reading…", until the read ends. Kept only in memory (ADR-0006).
  final Uint8List? frozen;

  /// [BoxFit.cover] for a shot, as the preview showed it; [BoxFit.contain] for a picked photo, shown whole.
  final BoxFit frozenFit;

  /// Opens the camera again, with a new [source]: Allow camera, Try again, and coming back to the app.
  final VoidCallback onRetry;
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

  /// The cut sheet being scanned; null when the quiz is not known, for a neutral guide.
  final Template? guide;

  /// Drawn over the guide and under the top row and the card, so a card always paints over it. Given the guide's rect
  /// in the layer's own coordinates and the layer's global top-left, for rects that are global.
  final Widget Function(Rect guide, Offset origin)? flight;

  @override
  State<CameraPane> createState() => _CameraPaneState();
}

class _CameraPaneState extends State<CameraPane> {
  /// Camera panes on screen: while there is one, the app stays upright.
  static var _upright = 0;
  final _readings = CornerReadings();
  StreamSubscription<void>? _seen;
  StreamSubscription<String?>? _hints;
  String? _hint;
  CameraOff? _off; // why there is no camera; null while it works or is opening
  var _settingsFailed = false; // Open settings did not open
  final _layoutKey = GlobalKey(), _guideKey = GlobalKey();
  late final AppLifecycleListener _life = AppLifecycleListener(onResume: _onResume);

  @override
  void initState() {
    super.initState();
    _life; // starts listening
    if (_upright++ == 0) SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _watch(widget.source);
  }

  @override
  void didUpdateWidget(CameraPane old) {
    super.didUpdateWidget(old);
    if (identical(old.source, widget.source)) return;
    _off = null;
    _settingsFailed = false;
    _seen?.cancel();
    _hints?.cancel();
    _hint = null;
    _readings.clear();
    _watch(widget.source);
  }

  /// A failed open and a fault after opening both land here: [source] then [CaptureSource.broken].
  void _watch(Future<CaptureSource> source) {
    source.then((s) {
      if (!mounted || !identical(source, widget.source)) return;
      _seen = s.seen.listen(_readings.add);
      _hints = s.hints.listen((h) => setState(() => _hint = h));
    }, onError: (Object _) {}); // reported below
    source.then((s) => s.broken).then<void>((_) {}, onError: (Object e) async {
      final off = await cameraOff(e);
      if (mounted && identical(source, widget.source)) setState(() => _off = off);
    });
  }

  /// Back from Settings (or from the other app that held the camera): try again when that can work now.
  Future<void> _onResume() async {
    final off = _off, source = widget.source;
    if (off == CameraOff.failed) return widget.onRetry();
    if (off != CameraOff.ask && off != CameraOff.settings) return;
    if (await cameraPermission() == 'allowed' && mounted && _off == off && identical(source, widget.source)) widget.onRetry();
  }

  Future<void> _openSettings() async {
    try {
      await openAppSettings();
    } catch (_) {
      if (mounted) setState(() => _settingsFailed = true); // never a silent tap
    }
  }

  @override
  void dispose() {
    _life.dispose();
    _seen?.cancel();
    _hints?.cancel();
    _readings.dispose();
    if (--_upright == 0) SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  /// The flight layer, once the guide has been laid out (it has been by the time a sheet is saved). The flight starts
  /// on the sheet's outline, not the box around it.
  Widget? _flight() {
    final build = widget.flight;
    final layout = _layoutKey.currentContext?.findRenderObject();
    Element? outline;
    void find(Element e) {
      if (outline != null) return;
      if (e.widget.key == _Guide.outline) {
        outline = e;
        return;
      }
      e.visitChildren(find);
    }

    (_guideKey.currentContext as Element?)?.visitChildren(find);
    final box = outline?.findRenderObject();
    if (build == null || layout is! RenderBox || box is! RenderBox || !layout.hasSize || !box.hasSize) return null;
    return build(box.localToGlobal(Offset.zero, ancestor: layout) & box.size, layout.localToGlobal(Offset.zero));
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: cameraBlack,
      child: FutureBuilder(
        future: widget.source,
        builder: (context, snap) {
          final source = snap.data;
          final off = _off;
          final inset = MediaQuery.paddingOf(context); // read above the SafeArea, which removes it
          final topRow = Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start, // the X stays level with the counter when "1 moved" sits under it
                                  spacing: 8,
                                  children: [
                                    widget.leading ?? (Navigator.canPop(context) ? const BackButton(color: Colors.white) : const SizedBox.shrink()),
                                    if (widget.top != null) Expanded(child: widget.top!) else const Spacer(),
                                  ],
                                ),
                              );
          return Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (source != null && off == null) source.preview(),
                    if (widget.frozen case final photo? when off == null) _Frozen(photo, widget.frozenFit, key: ObjectKey(photo)), // a new photo flashes again
                    if (off != null)
                      SafeArea(
                        bottom: false,
                        child: Column(children: [
                          topRow,
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, box) => SingleChildScrollView(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(minHeight: box.maxHeight),
                                  child: Center(child: _CameraOffState(off, settingsFailed: _settingsFailed, onRetry: widget.onRetry, onSettings: _openSettings)),
                                ),
                              ),
                            ),
                          ),
                        ]),
                      )
                    else
                    // The guide fills the box between the top row and the hint; the pane clips its dim to the camera.
                    ClipRect(
                      child: SafeArea(
                        bottom: false,
                        child: CustomMultiChildLayout(
                          key: _layoutKey,
                          delegate: _CameraLayout(inset),
                          children: [
                            // a picture only: capture never looks at it
                            // hidden while a photo is read: the frozen paper is what counts
                            LayoutId(
                                id: _Slot.guide,
                                child: Offstage(
                                    offstage: widget.frozen != null,
                                    child: ExcludeSemantics(child: KeyedSubtree(key: _guideKey, child: _Guide(widget.guide, _readings))))),
                            // in the preview's own box (behind the system bars too), under the row and any card
                            if (source != null)
                              LayoutId(id: _Slot.found, child: Offstage(offstage: widget.frozen != null, child: FoundCorners(_readings, source))),
                            // never shown: the room the tallest hints take, so no hint ever covers the guide
                            LayoutId(
                              id: _Slot.hint,
                              // as big as the biggest child; it shows only the first, an empty box
                              child: IndexedStack(children: [const SizedBox.shrink(), const _HintPill(CaptureGate.taken), const _HintPill(CaptureGate.ready), const _HintPill(CaptureGate.stuck), const _HintPill(CaptureGate.stuckFlat)]),
                            ),
                            if (_flight() case final flight?) LayoutId(id: _Slot.flight, child: flight),
                            LayoutId(id: _Slot.row, child: topRow),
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
                                    : _HintPill(widget.frozen != null ? 'Reading…' : _hint ?? 'Point at the sheet')),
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
                  // the shutter dead centre (no torch since 2026-12-09: its glint hides pencil marks); the pill in the right half
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: widget.onPickPhoto == null
                              ? null
                              : CameraButton(
                                  icon: BoardIcons.image,
                                  label: 'Photos',
                                  tooltip: 'Scan a photo from your phone',
                                  onPressed: widget.busy ? null : widget.onPickPhoto,
                                ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        enabled: off != null ? false : null, // "Take the photo now, disabled"
                        child: Tooltip(
                          message: 'Take the photo now',
                          child: InkResponse(
                            // the preview check holds the shutter, but only until the hint turns to [CaptureGate.stuckFlat]
                            onTap: snap.hasData && !widget.busy && off == null && _hint != CaptureGate.flat ? widget.onShutter : null,
                            radius: 40,
                            child: Container(
                              width: 84, // 66 solid, a 5 dark gap, a 4 ring
                              height: 84,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: off != null ? Colors.white38 : Colors.white, width: 4),
                              ),
                              padding: const EdgeInsets.all(5),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: off != null ? Colors.white38 : widget.busy || _hint == CaptureGate.flat ? Colors.white54 : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          // at big text a wide pill shrinks rather than touch the shutter; still works: not dimmed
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

/// Why there is no camera, in one line and at most one button. Camera colours, the same in both themes.
class _CameraOffState extends StatelessWidget {
  const _CameraOffState(this.kind, {required this.settingsFailed, required this.onRetry, required this.onSettings});
  final CameraOff kind;
  final bool settingsFailed;
  final VoidCallback onRetry, onSettings;

  @override
  Widget build(BuildContext context) {
    final (line, button, onTap) = switch (kind) {
      CameraOff.ask => ('BubbleLibre needs the camera to scan sheets.', 'Allow camera', onRetry),
      CameraOff.settings when settingsFailed => (
          "Couldn't open settings. Open your phone's Settings, then Apps, then BubbleLibre, then Permissions.",
          'Open settings',
          onSettings
        ),
      CameraOff.settings => (
          'BubbleLibre needs the camera to scan sheets. In Settings, tap Permissions, then Camera, and allow it.',
          'Open settings',
          onSettings
        ),
      CameraOff.failed => ("The camera didn't start. If another app is using it, close that app, then tap Try again.", 'Try again', onRetry),
      CameraOff.noCamera => ("BubbleLibre can't find a camera on this phone, so it can't scan sheets.", null, null),
    };
    final p = Palette.light;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF23262A)),
                child: BoardIcons.cameraOff(size: 30, color: Colors.white, stroke: 2),
              ),
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              // the board's 300; wider with big text, so the button stays in view (the padding caps it)
              constraints: BoxConstraints(maxWidth: 300 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0)),
              child: Text(line, textAlign: TextAlign.center, style: sheetText(17, weight: FontWeight.w700, color: Colors.white).copyWith(height: 1.4)),
            ),
            if (button != null) ...[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: p.paper,
                  foregroundColor: p.ink,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  textStyle: sheetText(16, weight: FontWeight.w800),
                ),
                child: Text(button),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _Slot { guide, found, hint, flight, row, body }

/// The top row, and under it the body (a card or the hint). The guide's box is 16 from the sides; at least 72 from
/// the top and 8 under the row, which grows when "1 moved" shows; and at least 64 from the foot and 8 over the tallest
/// hint, so the pills never cover it on a small phone or with big text.
class _CameraLayout extends MultiChildLayoutDelegate {
  _CameraLayout(this.inset);

  /// What the SafeArea around this layout took off the camera's box.
  final EdgeInsets inset;

  @override
  void performLayout(Size size) {
    final row = layoutChild(_Slot.row, BoxConstraints.tightFor(width: size.width)).height; // unbounded height, as in a Column
    final hint = layoutChild(_Slot.hint, BoxConstraints(maxWidth: math.max(0, size.width - 32))).height;
    final top = math.max(72.0, row + 8), bottom = math.max(64.0, hint + 24 + 8);
    layoutChild(_Slot.guide, BoxConstraints.tight(Size(math.max(0, size.width - 32), math.max(0, size.height - top - bottom))));
    positionChild(_Slot.guide, Offset(16, top));
    if (hasChild(_Slot.found)) {
      layoutChild(_Slot.found, BoxConstraints.tight(Size(size.width + inset.horizontal, size.height + inset.top)));
      positionChild(_Slot.found, Offset(-inset.left, -inset.top));
    }
    if (hasChild(_Slot.flight)) {
      layoutChild(_Slot.flight, BoxConstraints.tight(size));
      positionChild(_Slot.flight, Offset.zero);
    }
    layoutChild(_Slot.body, BoxConstraints.tight(Size(size.width, math.max(0, size.height - row))));
    positionChild(_Slot.body, Offset(0, row));
  }

  @override
  bool shouldRelayout(_CameraLayout old) => old.inset != inset;
}

/// With a [sheet], the outline of its shape, a hollow target where each corner square not yet [read] belongs, and the
/// camera outside it dimmed. Without, four corner brackets that promise no shape. Camera colours, so the same in both themes.
class _Guide extends StatelessWidget {
  const _Guide(this.sheet, this.read);
  final Template? sheet;
  final CornerReadings read;

  static const outline = Key('sheet-guide');

  /// One child in each corner.
  static List<Widget> _corners(Widget Function(Alignment) child) => [
        for (final a in const [Alignment.topLeft, Alignment.topRight, Alignment.bottomLeft, Alignment.bottomRight])
          Align(alignment: a, child: child(a)),
      ];

  @override
  Widget build(BuildContext context) {
    final t = sheet;
    if (t == null) {
      const round = Radius.circular(10);
      return ValueListenableBuilder(
        valueListenable: read,
        builder: (context, found, _) => Stack(
        key: outline,
        fit: StackFit.expand,
        children: _corners((a) {
          final top = a.y < 0, left = a.x < 0;
          final corner = top ? (left ? 0 : 1) : (left ? 3 : 2); // 0 TL, 1 TR, 2 BR, 3 BL
          final seen = found.containsKey(corner);
          final arm = seen ? const BorderSide(color: foundGreen, width: 5) : const BorderSide(color: Color(0xD9FFFFFF), width: 3);
          return Container(
            key: seen ? Key('found-$corner') : null,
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
      ),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: t.widthMm / t.heightMm,
        child: CustomPaint(
          key: outline,
          painter: const _DimOutside(),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(border: Border.all(color: const Color(0xBFFFFFFF), width: 2), borderRadius: BorderRadius.circular(8)),
            // the sheet's corner squares, which the hint asks for, where and as big as the paper has them
            child: LayoutBuilder(
              builder: (context, box) => ValueListenableBuilder(
                valueListenable: read,
                builder: (context, found, _) {
                  final mm = box.maxWidth / t.widthMm;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final MapEntry(key: corner, value: square) in t.markerSquaresMm().entries)
                        Positioned.fromRect(
                          key: Key(found.containsKey(corner) ? 'found-$corner' : 'target-$corner'),
                          rect: Rect.fromPoints(square[0] * mm, square[2] * mm),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                                border: found.containsKey(corner)
                                    ? Border.all(color: foundGreen, width: 4.5)
                                    : Border.all(color: const Color(0xE6FFFFFF), width: 2.5),
                                borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                    ],
                  );
                },
              ),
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
    final ready = text == CaptureGate.ready, stuck = text == CaptureGate.stuck || text == CaptureGate.stuckFlat;
    final colour = ready ? Palette.light.ink : Colors.white;
    final words = Text(text, textAlign: TextAlign.center, textWidthBasis: TextWidthBasis.longestLine, style: sheetText(ready ? 16 : 15, weight: ready ? FontWeight.w800 : FontWeight.w700, color: colour));
    final glyph = ready ? BoardIcons.circleCheck(size: 20, color: colour, stroke: 2.2) : text == CaptureGate.taken ? BoardIcons.circleCheck(size: 18, color: colour, stroke: 2.2) : stuck ? BoardIcons.arrowDown(size: 18, color: colour, stroke: 2.2) : null;
    final pill = Container(
      constraints: const BoxConstraints(maxWidth: 320), // the board's
      padding: EdgeInsets.symmetric(horizontal: ready ? 16 : 14, vertical: ready ? 10 : 8),
      decoration: BoxDecoration(color: ready ? Palette.light.paper : Colors.black54, borderRadius: BorderRadius.circular(ready ? 22 : 20)),
      child: glyph == null
          ? words
          : Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [ExcludeSemantics(child: glyph), Flexible(child: words)]),
    );
    // only ready and stuck are announced: reading out every hint would chatter
    if (!stuck) return ready ? Semantics(container: true, liveRegion: true, child: pill) : pill;
    // 100 characters at text x2 are taller than the camera and would shrink the guide to nothing: cap this one pill at x1.5
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.5, child: Semantics(container: true, liveRegion: true, child: pill));
  }
}

/// The photo being read, over the camera, with a white flash that fades in 0.2 s (none when animations are off). Its
/// decoded copy leaves the image cache when it goes, so no photo outlives its read (ADR-0006).
class _Frozen extends StatefulWidget {
  const _Frozen(this.photo, this.fit, {super.key});
  final Uint8List photo;
  final BoxFit fit;

  @override
  State<_Frozen> createState() => _FrozenState();
}

class _FrozenState extends State<_Frozen> {
  late final _image = ResizeImage(MemoryImage(widget.photo), width: 1080);

  @override
  void dispose() {
    _image.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: cameraBlack),
          Image(image: _image, key: const Key('frozen-photo'), fit: widget.fit, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          if (!MediaQuery.disableAnimationsOf(context))
            TweenAnimationBuilder(
              tween: Tween(begin: .7, end: 0.0),
              duration: const Duration(milliseconds: 200),
              builder: (context, a, _) => IgnorePointer(child: ColoredBox(color: Colors.white.withValues(alpha: a))),
            ),
        ]),
      );
}

/// A round button beside the shutter with its name under it. Dim while [onPressed] is null.
class CameraButton extends StatelessWidget {
  const CameraButton({super.key, required this.icon, required this.label, required this.tooltip, required this.onPressed});

  final BoardIcon icon;
  final String label, tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final off = onPressed == null;
    return Column(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
      IconButton(
        tooltip: tooltip,
        style: IconButton.styleFrom(
          fixedSize: const Size(56, 56),
          backgroundColor: Colors.white.withValues(alpha: .14),
          disabledBackgroundColor: Colors.white.withValues(alpha: .06),
          side: BorderSide(color: Colors.white.withValues(alpha: off ? .2 : .5), width: 1.5),
        ),
        color: Colors.white,
        disabledColor: Colors.white38,
        icon: icon(size: 26, stroke: 2.2),
        onPressed: onPressed,
      ),
      // the tooltip already names the button for a screen reader
      ExcludeSemantics(
        child: Text(label, style: sheetText(12, weight: FontWeight.w700, color: off ? Colors.white38 : Colors.white70)),
      ),
    ]);
  }
}
