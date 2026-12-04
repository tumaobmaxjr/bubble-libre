const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
/// 'Wed, Nov 4'.
String dayLabel(DateTime d) => '${weekdays[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}';

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Calendar days on the phone's clock from [then] to [now]; a [then] in the future counts as today.
int daysAgo(DateTime then, DateTime now) {
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(then.year, then.month, then.day)).inDays;
  return days < 0 ? 0 : days;
}
