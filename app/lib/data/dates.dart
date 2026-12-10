const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
/// 'Wed, Nov 4'.
String dayLabel(DateTime d) => '${weekdays[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}';

/// 'Dec 9, 4:31 PM': when a sheet was scanned.
String scannedLabel(DateTime at) => '${months[at.month - 1]} ${at.day}, ${timeLabel(at)}';

/// '1:15 PM'.
String timeLabel(DateTime at) => '${at.hour % 12 == 0 ? 12 : at.hour % 12}:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Calendar days on the phone's clock from [then] to [now]; a [then] in the future counts as today.
int daysAgo(DateTime then, DateTime now) {
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(then.year, then.month, then.day)).inDays;
  return days < 0 ? 0 : days;
}
