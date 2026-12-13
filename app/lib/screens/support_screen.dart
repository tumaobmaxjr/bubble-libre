import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/board_icons.dart';
import '../widgets/link_row.dart';
import '../widgets/page.dart';
import '../widgets/ruled.dart';

/// How to support BubbleLibre. All of it is in the app, so it works offline; only Message the developer leaves it.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  static final _items = [
    (BoardIcons.wrench, 'Maintenance'),
    (BoardIcons.bug, 'Fixing bugs'),
    (BoardIcons.sparkle, 'New features'),
    (BoardIcons.coffee, 'Coffee'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = Divider(height: 1, thickness: 1, color: p.hairline);
    Text muted(String t, double size) => Text(t, style: sheetText(size, color: p.muted).copyWith(height: 1.45));
    return TitledPage(
      title: 'Support BubbleLibre',
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 16),
          child: Text('BubbleLibre is free, has no ads, and never will. It\'s made by one developer, Max. If it saves you time, buy him a coffee.',
              style: sheetText(16, color: p.ink).copyWith(height: 1.45)),
        ),
        const _QrCard(),
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 10, gutter, 0),
          child: Text('Scan with GCash, Maya or any bank app. Every coffee counts.', textAlign: TextAlign.center, style: sheetText(13, color: p.muted)),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(gutter, 14, gutter, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
          child: Row(spacing: 10, children: [
            BoardIcons.shield(size: 18, color: p.ink),
            Expanded(child: Text("The only official QR is in the BubbleLibre app and on the website's Support page. We never send it by chat. Before you pay, check that the receiver's name starts with Max and the bank is MariBank.", style: sheetText(14, color: p.ink).copyWith(height: 1.4))),
          ]),
        ),
        const Eyebrow('Where your support goes', padding: EdgeInsets.fromLTRB(gutter, 22, gutter, 8)),
        for (final (icon, name) in _items) ...[
          RuledRow(gap: 14, leading: IconTile(icon), title: Text(name, style: sheetText(17, color: p.ink))),
          line,
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 18, gutter, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
            Text('Supporters', style: sheetText(17, weight: FontWeight.w700, color: p.ink)),
            muted('To see our supporters, or to be named as one, message the developer. You\'re welcome whether you gave or not.', 14),
          ]),
        ),
        const RuledList(rows: [MessageDeveloperRow()]),
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 14, gutter, 22),
          child: muted('The app stays free whether you give or not. Thank you for trusting it with your class.', 14),
        ),
      ]),
    );
  }
}

/// The owner's MariBank QR Ph card, for another phone to scan: always on white, and never scaled with the text.
class _QrCard extends StatelessWidget {
  const _QrCard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // 32 of padding (15 and the 1 border, each side) and the gutters; the 558 x 781 card keeps its shape.
    final width = min(MediaQuery.sizeOf(context).width - 2 * gutter - 32, 320.0);
    return Center(
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.paper.computeLuminance() > .5 ? p.hairline : p.outline),
        ),
        child: Image.asset('assets/support/maribank-card.png',
            width: width, height: width * 781 / 558, semanticLabel: 'MariBank QR Ph code for Max. Scan it with GCash, Maya or a bank app.'),
      ),
    );
  }
}
