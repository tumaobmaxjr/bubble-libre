import 'package:flutter/material.dart';

import '../theme.dart';

/// A yellow pill behind [child]. Only for "to check" and "needs review".
class Highlight extends StatelessWidget {
  const Highlight({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.needsYou, borderRadius: BorderRadius.circular(6)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: DefaultTextStyle.merge(style: TextStyle(color: p.onNeedsYou), child: child),
      ),
    );
  }
}
