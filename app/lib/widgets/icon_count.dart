import 'package:flutter/material.dart';

import '../theme.dart';
import 'board_icons.dart';

/// A bare number after an icon. [label] is what it means in full ("3 sheets to check"), for a screen
/// reader and a long press: the icon and number alone say little.
class IconCount extends StatelessWidget {
  const IconCount(this.icon, this.value, {super.key, required this.label, this.color, this.weight = FontWeight.w400, this.iconSize = 14, this.textSize = 13});

  final BoardIcon icon;
  final String value, label;
  final Color? color;
  final FontWeight weight;
  final double iconSize, textSize;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.muted;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: FittedBox( // a row squeezed by a wide pill at big text shrinks instead of overflowing
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
          icon(size: iconSize, color: c),
          Text(value, style: sheetText(textSize, weight: weight, color: c)),
        ])),
      ),
    );
  }
}
