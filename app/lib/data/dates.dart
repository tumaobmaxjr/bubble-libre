const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
/// 'Wed, Nov 4'.
String dayLabel(DateTime d) => '${weekdays[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}';

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
