import 'package:flutter/material.dart';

import '../data/xlsx_writer.dart' show monthName;
import '../theme.dart';
import 'page.dart';
import 'board_icons.dart';
import 'ruled.dart';

/// 'BubbleLibre backup 2026-12-10.xlsx' as 'Dec 10, 2026'.
String backupDateLabel(String name) {
  final m = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(name)!;
  return '${monthName(int.parse(m[2]!)).substring(0, 3)} ${int.parse(m[3]!)}, ${m[1]}';
}

/// The backups of both places, newest first, then 'Choose another file'. Pops the chosen one, an empty name for
/// another file, null on cancel.
Future<({String place, String name})?> showRestoreSheet(BuildContext context, List<({String place, String name})> backups) {
  final sorted = [...backups]..sort((a, b) {
      final byDate = b.name.compareTo(a.name); // ISO dates sort as text
      return byDate != 0 ? byDate : b.place.compareTo(a.place); // phone first
    });
  return showPaperSheet<({String place, String name})>(context, (context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12), child: Text('Restore from a backup', style: sheetTitle(p.ink))),
        RuledList(rows: [
          for (final b in sorted)
            RuledRow(
              gap: 14,
              leading: IconTile(b.place == 'cloud' ? BoardIcons.cloud : BoardIcons.phone),
              title: Text(backupDateLabel(b.name), semanticsLabel: '${backupDateLabel(b.name)}, ${b.place == 'cloud' ? 'in the cloud' : 'on this phone'}', style: sheetText(17, color: p.ink)),
              onTap: () => Navigator.pop(context, b),
            ),
          RuledRow(title: Text('Choose another file', style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, (place: '', name: ''))),
        ]),
      ]),
    );
  });
}
