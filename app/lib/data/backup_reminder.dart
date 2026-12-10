/// When the last backup was, and when Home reminds the teacher to make one.
library;

import 'dates.dart';
import 'quiz_data.dart' show plural;

/// One of the two places a backup is saved to: on this phone or in the cloud.
/// [set]: a folder is chosen; [lost]: the app can no longer use it; [error]: the last automatic run failed for a
/// reason other than a lost folder; [editsKept]: the name the teacher's edited Gradebook.xlsx was kept under by the
/// last run that found one; [savedAt]: when this place last got a backup from the app.
typedef PlaceState = ({bool set, bool lost, bool error, String? editsKept, DateTime? savedAt});

/// [sheetsSince] and [oldestSince] are the sheets saved after [lastBackup] (all of them without one).
/// [hasData]: some quiz or class list exists. [lastWhere]: the places ('phone', 'cloud') the last backup was written
/// into (empty: shared by hand, or a restore).
typedef BackupState = ({
  DateTime? lastBackup,
  DateTime? closedAt,
  int sheetsSince,
  DateTime? oldestSince,
  bool hasData,
  PlaceState phone,
  PlaceState cloud,
  Set<String> lastWhere,
});

/// Sheets not in a backup, a backup over 7 days old (before the first one: a sheet 7 days old), and
/// Not now not tapped in the last 7 days.
bool showBackupCard(BackupState s, DateTime now) {
  if (s.sheetsSince == 0) return false;
  if (s.closedAt case final closed? when daysAgo(closed, now) <= 7) return false;
  return switch (s.lastBackup) {
    final last? => daysAgo(last, now) > 7,
    null => daysAgo(s.oldestSince!, now) >= 7,
  };
}

/// The second line of Settings' Back up row.
String lastBackupLine(BackupState s, DateTime now) {
  final last = s.lastBackup;
  // no date but data: an older version may have made backups, so "never" could be false
  if (last == null) return 'Last backup: ${s.hasData ? 'not recorded yet' : 'never'}';
  final days = daysAgo(last, now);
  final when = switch (days) { 0 => 'today', 1 => 'yesterday', _ => '$days days ago' };
  final on = [
    if (s.lastWhere.contains('phone') && s.phone.set && !s.phone.lost) 'on this phone',
    if (s.lastWhere.contains('cloud') && s.cloud.set && !s.cloud.lost) 'in the cloud',
  ];
  return 'Last backup: $when${on.isEmpty ? '' : ', ${on.join(' and ')}'}${days > 7 && s.sheetsSince > 0 ? ' · ${plural(s.sheetsSince, 'sheet')} since' : ''}';
}

/// The status line of one place's row in Settings, most urgent first; null when there is nothing to say.
String? folderStatusLine(BackupState s, PlaceState p, DateTime now, {required bool saving, bool pending = false}) {
  if (!p.set) return null;
  if (p.lost) return "⚠ Couldn't save. Folder not found. Tap to pick again.";
  if (p.error) return "⚠ Couldn't save last time. It tries again when you leave the app.";
  if (p.editsKept case final kept?) {
    return '⚠ Gradebook.xlsx was edited outside the app. Your copy was kept as "${kept.replaceFirst(RegExp(r'\.xlsx$'), '')}".';
  }
  if (saving) return '↻ Saving…';
  if (pending) return '• Saving soon…';
  if (s.sheetsSince > 0) return '• ${plural(s.sheetsSince, 'new sheet')}. Saves when you leave the app.';
  final last = p.savedAt;
  if (last == null) return null;
  final days = daysAgo(last, now);
  return '✓ Saved ${switch (days) { 0 => 'today', 1 => 'yesterday', _ => '${months[last.month - 1]} ${last.day}' }}, ${timeLabel(last)}';
}

String backupCardBody(BackupState s, DateTime now) {
  final n = s.sheetsSince;
  final last = s.lastBackup;
  if (last == null) return 'No backup recorded yet. A backup file keeps your ${plural(n, 'scanned sheet')} if this phone is lost.';
  return 'Your last backup was ${daysAgo(last, now)} days ago. ${plural(n, 'sheet was', 'sheets were')} scanned since. '
      'A backup file keeps ${n == 1 ? 'it' : 'them'} if this phone is lost.';
}
