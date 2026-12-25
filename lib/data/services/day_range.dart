/// Whether [t] falls on a day from [start] through [end], both days whole.
///
/// Every report figure (sales, refunds, expenses, staff) filters through
/// this one rule. Before, each did `t.isAfter(start) && t.isBefore(end + 1
/// day)`, which dropped anything stamped exactly at midnight on the first day
/// (expenses are often dated that way) and, for "Last month", whose end was
/// 23:59:59 on its last day, also counted the 1st of the following month.
bool inDayRange(DateTime t, DateTime start, DateTime end) {
  final from = DateTime(start.year, start.month, start.day);
  final until = DateTime(end.year, end.month, end.day + 1);
  return !t.isBefore(from) && t.isBefore(until);
}
