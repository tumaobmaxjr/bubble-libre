import 'package:flutter/material.dart';

import '../theme.dart';

BorderSide _rule(BuildContext context) => BorderSide(color: context.palette.rule, width: 1.5);

/// Rows ruled like a gradebook page, not cards. Not scrollable: put it in a scroll view when long.
class RuledList extends StatelessWidget {
  const RuledList({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: _rule(context))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
    );
  }
}

class RuledRow extends StatelessWidget {
  const RuledRow({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap});

  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: _rule(context))),
        child: Row(
          spacing: 10,
          children: [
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
    );
  }
}
