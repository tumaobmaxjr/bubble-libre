import 'package:flutter/material.dart';

import '../theme.dart';
import 'board_icons.dart';

/// A yellow pill behind [child]: 26 high, stadium, with an optional flag. Only for "to check" and "needs review".
class Highlight extends StatelessWidget {
  const Highlight({super.key, required this.child, this.icon = false});

  final Widget child;

  /// A flag before the words.
  final bool icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(999)),
      child: DefaultTextStyle.merge(
        style: sheetText(12, weight: FontWeight.w800, color: p.onNeedsYou),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
          if (icon) BoardIcons.flag(size: 14, color: p.onNeedsYou),
          Flexible(child: child),
        ]),
      ),
    );
  }
}
