import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme.dart';
import 'board_icons.dart';

/// A row that slides left to show [actions] (label, colour, icon, what it does). A screen reader gets the
/// actions without the swipe.
class SwipeActions extends StatefulWidget {
  const SwipeActions({super.key, required this.child, required this.actions, this.subject});

  final Widget child;
  final List<(String, Color, BoardIcon, VoidCallback)> actions;

  /// Whom the actions are for, said after each to a screen reader: "Rename Grade 8 Kamagong".
  final String? subject;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions> with SingleTickerProviderStateMixin {
  static const _actionWidth = 76.0;
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));

  double get _width => _actionWidth * widget.actions.length;

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _run(VoidCallback action) {
    _open.reverse();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      customSemanticsActions: {
        for (final (label, _, _, action) in widget.actions)
          CustomSemanticsAction(label: widget.subject == null ? label : '$label ${widget.subject}'): action,
      },
      child: GestureDetector(
        onHorizontalDragUpdate: (d) => _open.value -= d.primaryDelta! / _width,
        onHorizontalDragEnd: (d) =>
            _open.value >= .5 || d.primaryVelocity! < -300 ? _open.forward() : _open.reverse(),
        child: AnimatedBuilder(
          animation: _open,
          builder: (context, row) => Stack(children: [
            // Only there once swiped: closed, they must take no taps and say nothing to a screen reader.
            if (_open.value > 0)
              Positioned.fill(
                child: Row(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (label, color, icon, action) in widget.actions)
                    SizedBox(
                      width: _actionWidth,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: p.paper,
                          shape: const RoundedRectangleBorder(),
                          padding: EdgeInsets.zero,
                          textStyle: sheetText(12, weight: FontWeight.w700),
                        ),
                        onPressed: () => _run(action),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 4, children: [
                          icon(size: 20, color: p.paper),
                          Text(label),
                        ]),
                      ),
                    ),
                ]),
              ),
            Transform.translate(
              offset: Offset(-_width * _open.value, 0),
              child: _open.value == 0
                  ? row
                  // While open, a tap on the row only closes it.
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _open.reverse,
                      child: AbsorbPointer(child: row),
                    ),
            ),
          ]),
          child: Material(color: p.paper, child: widget.child),
        ),
      ),
    );
  }
}
