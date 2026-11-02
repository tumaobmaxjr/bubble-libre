import 'package:flutter/material.dart';

import '../theme.dart';

/// A yellow highlighter swipe behind [child]. Only for "to check" and "needs review".
class Highlight extends StatelessWidget {
  const Highlight({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      // Hard colour stops: the marker covers the middle 76% of the line, like a real swipe.
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00FFE14D), Color(0x00FFE14D), highlighter, highlighter, Color(0x00FFE14D), Color(0x00FFE14D)],
          stops: [0, .12, .12, .88, .88, 1],
        ),
      ),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: child),
    );
  }
}
