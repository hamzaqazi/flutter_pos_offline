import 'package:hive/hive.dart';

/// Order numbers called out at the counter ("Token 23"). They start at 1
/// each day, so they stay short.
class OrderTokens {
  OrderTokens._();

  static const _dayKey = 'token_day';
  static const _lastKey = 'token_last';

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// The token after [last], given out on [lastDay]: 1 on a new day.
  static int after({
    required String? lastDay,
    required int last,
    required DateTime now,
  }) => lastDay == _day(now) ? last + 1 : 1;

  /// The token the next sale made at [now] will get, without using it up
  /// (the receipt preview shows it before the sale is saved).
  static int peek(DateTime now) {
    final box = Hive.box('settings');
    return after(
      lastDay: box.get(_dayKey) as String?,
      last: (box.get(_lastKey) as num?)?.toInt() ?? 0,
      now: now,
    );
  }

  /// Uses up [token] for a sale saved at [now].
  static void claim(int token, DateTime now) {
    final box = Hive.box('settings');
    box.put(_dayKey, _day(now));
    box.put(_lastKey, token);
  }
}
