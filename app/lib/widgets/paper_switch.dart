import 'package:flutter/material.dart';

import '../theme.dart';

/// The board's switch: 48×28, no ring, a 22 thumb. Off the track is the outline colour; Material's
/// switch cannot be themed to this size. The tap area stays 48 high.
class PaperSwitch extends StatelessWidget {
  const PaperSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final light = Theme.of(context).brightness == Brightness.light;
    return Semantics(
      toggled: value,
      onTap: () => onChanged(!value),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 48,
              height: 28,
              padding: const EdgeInsets.all(3),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(color: value ? p.ink : p.outline, borderRadius: BorderRadius.circular(999)),
              // Off in dark mode the thumb is ink: paper on the outline track would vanish (classes D19).
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: value || light ? p.paper : p.ink, shape: BoxShape.circle),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
