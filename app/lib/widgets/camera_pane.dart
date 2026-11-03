import 'package:flutter/material.dart';

import '../engine/capture.dart';
import '../theme.dart';

const cameraDark = Color(0xFF3A3D40); // shown until the camera's picture arrives

/// The camera picture with the auto-capture hint, a message banner and the shutter.
class CameraPane extends StatelessWidget {
  const CameraPane({super.key, required this.source, required this.onShutter, this.busy = false, this.banner});

  final Future<CaptureSource> source;
  final VoidCallback onShutter;
  final bool busy;

  /// A message from the last capture, e.g. the engine's reason for refusing the photo.
  final String? banner;

  @override
  Widget build(BuildContext context) {
    final white = sheetText(15, weight: FontWeight.w700, color: Colors.white);
    return ColoredBox(
      color: cameraDark,
      child: FutureBuilder(
        future: source,
        builder: (context, snap) => Stack(
          fit: StackFit.expand,
          children: [
            if (snap.data case final s?) s.preview(),
            SafeArea(
              child: Column(
                children: [
                  Row(
                    children: [
                      if (Navigator.canPop(context)) BackButton(color: Colors.white),
                      Expanded(
                        child: StreamBuilder(
                          stream: snap.data?.hints,
                          builder: (context, hint) => Text(
                            snap.hasError
                                ? 'Could not open the camera: ${snap.error}'
                                : hint.data ?? 'Hold the phone over the sheet',
                            textAlign: TextAlign.center,
                            style: white,
                          ),
                        ),
                      ),
                      if (Navigator.canPop(context)) const SizedBox(width: 48),
                    ],
                  ),
                  if (banner != null)
                    Container(
                      margin: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: context.palette.paper, borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          Icon(Icons.error_outline, color: context.palette.ink),
                          Expanded(child: Text(banner!, style: sheetText(15))),
                        ],
                      ),
                    ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Semantics(
                      button: true,
                      child: Tooltip(
                        message: 'Scan sheet',
                        child: InkResponse(
                          onTap: snap.hasData && !busy ? onShutter : null,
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
                                color: busy ? Colors.white54 : Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
