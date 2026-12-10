/// When the last backup was, and when Home reminds the teacher to make one.
library;

import 'dates.dart';
import 'quiz_data.dart' show plural;

/// [sheetsSince] and [oldestSince] are the sheets saved after [lastBackup] (all of them without one).
/// [hasData]: some quiz or class list exists. [folderSet]: a backup folder is chosen; [folderLost]: the app can no longer use it.
/// [lastInFolder]: the last backup was written into that folder (not shared by hand, not a restore).
typedef BackupState = ({DateTime? lastBackup, DateTime? closedAt, int sheetsSince, DateTime? oldestSince, bool hasData, bool folderSet, bool folderLost, bool lastInFolder});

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

/// The second line of Settings' Save to a folder row, once the last backup was written there.
String lastSavedLine(BackupState s, DateTime now) {
  final days = daysAgo(s.lastBackup!, now);
  return 'Last saved: ${switch (days) { 0 => 'today', 1 => 'yesterday', _ => '$days days ago' }}';
}

String backupCardBody(BackupState s, DateTime now) {
  final n = s.sheetsSince;
  final last = s.lastBackup;
  if (last == null) return 'No backup recorded yet. A backup file keeps your ${plural(n, 'scanned sheet')} if this phone is lost.';
  return 'Your last backup was ${daysAgo(last, now)} days ago. ${plural(n, 'sheet was', 'sheets were')} scanned since. '
      'A backup file keeps ${n == 1 ? 'it' : 'them'} if this phone is lost.';
}
