import 'package:flutter/material.dart';

import '../engine/capture.dart';
import '../theme.dart';

/// The full-screen camera picture (always dark, whatever the theme) with a back button, an optional
/// [top] widget, a message card or the auto-capture hint, and a bottom bar: torch, shutter, [trailing].
class CameraPane extends StatefulWidget {
  const CameraPane({
    super.key,
    required this.source,
    required this.onShutter,
    this.busy = false,
    this.banner,
    this.top,
    this.card,
    this.trailing,
  });

  final Future<CaptureSource> source;
  final VoidCallback onShutter;
  final bool busy;

  /// A message from the last capture, e.g. the engine's reason for refusing the photo.
  final String? banner;

  /// Beside the back button, in the top row.
  final Widget? top;

  /// Above the bottom bar; replaces [banner] and the hint.
  final Widget? card;

  /// Right of the shutter, e.g. a Done button.
  final Widget? trailing;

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
    final white = sheetText(15, weight: FontWeight.w700, color: Colors.white);
    return ColoredBox(
      color: cameraBlack,
      child: FutureBuilder(
        future: widget.source,
        builder: (context, snap) {
          final source = _source = snap.data;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (source != null) source.preview(),
              SafeArea(
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (Navigator.canPop(context)) const BackButton(color: Colors.white),
                        if (widget.top != null) Expanded(child: widget.top!) else const Spacer(),
                      ],
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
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
                                      Icon(Icons.error_outline, color: context.palette.ink),
                                      Expanded(child: Text(widget.banner!, style: sheetText(15))),
                                    ],
                                  ),
                                )
                              : StreamBuilder(
                                  stream: source?.hints,
                                  builder: (context, hint) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                                    child: Text(
                                      snap.hasError
                                          ? 'Could not open the camera: ${snap.error}'
                                          : hint.data ?? 'Hold the phone over the sheet',
                                      textAlign: TextAlign.center,
                                      style: white,
                                    ),
                                  ),
                                )),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: IconButton(
                                tooltip: 'Torch',
                                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                                color: Colors.white,
                                icon: Icon(_torch ? Icons.flashlight_on_outlined : Icons.flashlight_off_outlined),
                                onPressed: source == null ? null : () => _toggleTorch(source),
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            child: Tooltip(
                              message: 'Scan sheet',
                              child: InkResponse(
                                onTap: snap.hasData && !widget.busy ? widget.onShutter : null,
                                radius: 40,
                                child: Container(
                                  width: 72,
                                  height: 72,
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
                          Expanded(child: Align(alignment: Alignment.centerRight, child: widget.trailing)),
                        ],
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
