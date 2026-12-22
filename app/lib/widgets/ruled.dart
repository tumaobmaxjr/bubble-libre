import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import '../theme.dart';
import 'board_icons.dart';

/// Rows with a 1 px hairline above, between and below them.
/// Not scrollable: put it in a scroll view when long.
class RuledList extends StatelessWidget {
  const RuledList({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final line = Divider(height: 1, thickness: 1, color: context.palette.hairline);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final row in rows) ...[line, row],
      if (rows.isNotEmpty) line,
    ]);
  }
}

class RuledRow extends StatelessWidget {
  const RuledRow({super.key, this.leading, this.icon, required this.title, this.subtitle, this.trailing, this.onTap, this.tapHint, this.actions, this.gap = 10, this.horizontal = gutter, this.vertical = 12, this.subtitleGap = 0})
    : assert(leading == null || icon == null, 'pass either leading or icon');

  final Widget? leading;
  final IconData? icon;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// What a screen reader says a tap does, when "double tap to activate" isn't enough.
  final String? tapHint;

  /// Other things a screen reader can do with the row: a button inside it is merged into the row's one node and can't be reached.
  final Map<CustomSemanticsAction, VoidCallback>? actions;

  /// Space between the parts of the row: 14 on Home, 12 on Quiz and Results, 10 elsewhere.
  final double gap;

  /// Space at the row's ends: less inside a card, which has its own margin.
  final double horizontal;

  /// Space above and below the row's text: 11 on Results.
  final double vertical;

  /// Space between the title and the subtitle: 2 or 3 on the boards.
  final double subtitleGap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Semantics(
        onTapHint: tapHint,
        customSemanticsActions: actions,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical),
            child: Row(
              spacing: gap,
              children: [
                if (icon != null) Icon(icon, size: 24, color: context.palette.muted),
                ?leading,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DefaultTextStyle(style: text.bodyLarge!, child: title),
                      if (subtitle != null) Padding(padding: EdgeInsets.only(top: subtitleGap), child: DefaultTextStyle(style: text.bodySmall!, child: subtitle!)),
                    ],
                  ),
                ),
                if (trailing != null) DefaultTextStyle(style: text.bodyLarge!, child: trailing!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row's icon in its soft 36 square, as Settings draws it.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color});
  final BoardIcon icon;

  /// Ink unless the row is off.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
      child: ExcludeSemantics(child: icon(size: 20, color: color ?? p.ink)),
    );
  }
}
