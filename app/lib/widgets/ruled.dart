import 'package:flutter/material.dart';

import '../theme.dart';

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
  const RuledRow({super.key, this.leading, this.icon, required this.title, this.subtitle, this.trailing, this.onTap})
    : assert(leading == null || icon == null, 'pass either leading or icon');

  final Widget? leading;
  final IconData? icon;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            spacing: 10,
            children: [
              if (icon != null) Icon(icon, size: 24, color: context.palette.muted),
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle(style: text.bodyLarge!, child: title),
                    if (subtitle != null) DefaultTextStyle(style: text.bodySmall!, child: subtitle!),
                  ],
                ),
              ),
              if (trailing != null) DefaultTextStyle(style: text.bodyLarge!, child: trailing!),
            ],
          ),
        ),
      ),
    );
  }
}
