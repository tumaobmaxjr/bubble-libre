import 'package:flutter/material.dart';

import '../theme.dart';

enum BubbleState { empty, filled, faint }

/// An answer bubble drawn like the one on the printed sheet.
class Bubble extends StatelessWidget {
  const Bubble({super.key, this.label, this.state = BubbleState.empty, this.size = 34, this.onTap});

  final String? label;
  final BubbleState state;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fill = switch (state) {
      BubbleState.empty => Colors.transparent,
      BubbleState.filled => p.ink,
      BubbleState.faint => p.faint,
    };
    Widget bubble = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: p.ink, width: size < 20 ? 1.5 : 2),
      ),
      child: label == null
          ? null
          : Text(
              label!,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), // the circle is fixed: its letter must not clip
              style: sheetText(size * 14 / 34,
                  weight: FontWeight.w700, color: state == BubbleState.filled ? p.paper : p.ink),
            ),
    );
    if (onTap != null) {
      bubble = InkResponse(
        onTap: onTap,
        radius: size / 2 + 6,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(widthFactor: 1, heightFactor: 1, child: bubble), // 48 dp to tap, no wider
        ),
      );
    }
    if (label == null) return bubble;
    return Semantics(
      label: '$label, ${state.name}',
      button: onTap != null,
      excludeSemantics: true,
      child: bubble,
    );
  }
}
