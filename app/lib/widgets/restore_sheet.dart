import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../theme.dart';
import 'page.dart';
import 'board_icons.dart';
import 'ruled.dart';

/// A backup in a place's folder; [at] is when the file was last saved, null when the folder doesn't say.
typedef BackupFile = ({String place, String name, DateTime? at});

/// The day in the name, with [BackupFile.at]'s time when it is of that day. A file copied later has the copy's time: left out.
DateTime _when(BackupFile b) {
  final day = DateTime.parse(RegExp(r'\d{4}-\d{2}-\d{2}').firstMatch(b.name)![0]!);
  return b.at != null && isSameDay(b.at!, day) ? b.at! : day;
}

/// 'Dec 10, 2026, 1:16 PM', or 'Dec 10, 2026' with no time to show.
String _label(BackupFile b) {
  final at = _when(b);
  return '${months[at.month - 1]} ${at.day}, ${at.year}${at == b.at ? ', ${timeLabel(at)}' : ''}';
}

/// The backups of both places, newest first, then 'Choose another file'. Pops the chosen one, an empty name for
/// another file, null on cancel.
Future<BackupFile?> showRestoreSheet(BuildContext context, List<BackupFile> backups) {
  final sorted = [...backups]..sort((a, b) {
      final byTime = _when(b).compareTo(_when(a));
      return byTime != 0 ? byTime : b.place.compareTo(a.place); // phone first
    });
  return showPaperSheet<BackupFile>(context, (context) {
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
              // the file's own name, as Files and Drive show it; a screen reader says when and where instead
              title: Text(b.name, semanticsLabel: '${_label(b)}, ${b.place == 'cloud' ? 'in the cloud' : 'on this phone'}', style: sheetText(14, weight: FontWeight.w700, color: p.ink)),
              subtitleGap: 2,
              subtitle: ExcludeSemantics(child: Text('${_label(b)} · ${b.place == 'cloud' ? 'In the cloud' : 'On this phone'}', style: sheetText(13, color: p.muted))),
              onTap: () => Navigator.pop(context, b),
            ),
          RuledRow(title: Text('Choose another file', style: sheetText(17, color: p.ink)), onTap: () => Navigator.pop(context, (place: '', name: '', at: null))),
        ]),
      ]),
    );
  });
}
