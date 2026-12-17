import 'package:flutter/material.dart';

import '../data/stats.dart';
import '../theme.dart';
import 'board_icons.dart';

/// "Item analysis. Most missed: Q7, 9 of 14 right", on Results and on the quiz's page.
class ItemAnalysisRow extends StatelessWidget {
  const ItemAnalysisRow({super.key, required this.most, required this.onTap});
  final ({String? set, ItemStat item}) most;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette, i = most.item;
    final name = '${most.set == null ? '' : 'Set ${most.set} '}Q${i.label.replaceAll('.', '')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(gutter, 16, gutter, 0),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.outline)),
        clipBehavior: Clip.antiAlias,
        child: MergeSemantics(
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(spacing: 12, children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
                  child: BoardIcons.bars(size: 20, color: p.ink),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Item analysis', style: sheetText(16, weight: FontWeight.w700, color: p.ink)),
                    Text(i.right == i.counted ? 'No question was missed' : 'Most missed: $name, ${i.right} of ${i.counted} right', style: sheetText(13, color: p.muted)),
                  ]),
                ),
                BoardIcons.chevronRight(size: 17, color: p.muted, stroke: 2.2),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
