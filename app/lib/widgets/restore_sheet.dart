import 'package:flutter/material.dart';

import '../theme.dart';
import 'page.dart';
import 'ruled.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// 'BubbleLibre backup 2026-12-10.xlsx' as 'Dec 10, 2026'.
String backupDateLabel(String name) {
  final m = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(name)!;
  return '${_months[int.parse(m[2]!) - 1]} ${int.parse(m[3]!)}, ${m[1]}';
}

/// The folder's backups, newest first, then 'Choose another file'. Pops the chosen name, '' for another file, null on cancel.
Future<String?> showRestoreSheet(BuildContext context, List<String> names) {
  final sorted = [...names]..sort((a, b) => b.compareTo(a)); // ISO dates sort as text
  return showPaperSheet<String>(context, (context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12), child: Text('Restore from a backup', style: sheetTitle(p.ink))),
        RuledList(rows: [
          for (final name in sorted)
            RuledRow(title: Text(backupDateLabel(name), style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, name)),
          RuledRow(title: Text('Choose another file', style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, '')),
        ]),
      ]),
    );
  });
}
