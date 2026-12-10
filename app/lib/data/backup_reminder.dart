/// When the last backup was, and when Home reminds the teacher to make one.
library;

import 'dates.dart';
import 'quiz_data.dart' show plural;

/// [sheetsSince] and [oldestSince] are the sheets saved after [lastBackup] (all of them without one).
/// [hasData]: some quiz or class list exists. [folderSet]: a backup folder is chosen; [folderLost]: the app can no longer use it.
/// [lastInFolder]: the last backup was written into that folder (not shared by hand, not a restore).
/// [folderError]: the last automatic run failed for a reason other than a lost folder. [editsKept]: the name the
/// teacher's edited Gradebook.xlsx was kept under by the last run that found one.
typedef BackupState = ({
  DateTime? lastBackup,
  DateTime? closedAt,
  int sheetsSince,
  DateTime? oldestSince,
  bool hasData,
  bool folderSet,
  bool folderLost,
  bool lastInFolder,
  bool folderError,
  String? editsKept,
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
  return 'Last backup: $when${s.lastInFolder && s.folderSet && !s.folderLost ? ', on this phone' : ''}${days > 7 && s.sheetsSince > 0 ? ' · ${plural(s.sheetsSince, 'sheet')} since' : ''}';
}

/// The status line of Settings' Save to a folder row, most urgent first; null when there is nothing to say.
String? folderStatusLine(BackupState s, DateTime now, {required bool saving}) {
  if (!s.folderSet) return null;
  if (s.folderLost) return "⚠ Couldn't save. Folder not found. Tap to pick again.";
  if (s.folderError) return "⚠ Couldn't save last time. It tries again when you leave the app.";
  if (s.editsKept case final kept?) {
    return '⚠ Gradebook.xlsx was edited outside the app. Your copy was kept as "${kept.replaceFirst(RegExp(r'\.xlsx$'), '')}".';
  }
  if (saving) return '⟳ Saving…';
  if (s.sheetsSince > 0) return '• ${plural(s.sheetsSince, 'new sheet')}. Saves when you leave the app.';
  final last = s.lastBackup;
  if (last == null || !s.lastInFolder) return null;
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
