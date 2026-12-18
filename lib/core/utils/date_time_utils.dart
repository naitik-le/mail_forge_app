/// Date and time formatting helpers for MailForge.
abstract final class DateTimeUtils {
  static const List<String> _months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// Returns `true` when [a] and [b] fall on the same local calendar day.
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// Formats a message timestamp for list tiles:
  /// - Today: `HH:mm`
  /// - Yesterday: `Yesterday`
  /// - Same year: `MMM d` (e.g. `Dec 9`)
  /// - Older: `MMM d, yyyy`
  static String formatMessageTimestamp(DateTime utcTime, {DateTime? now}) {
    final local = utcTime.toLocal();
    final reference = (now ?? DateTime.now()).toLocal();

    if (isSameDay(local, reference)) {
      return formatTime24h(local);
    }

    final yesterday = DateTime(reference.year, reference.month, reference.day - 1);
    if (isSameDay(local, yesterday)) {
      return 'Yesterday';
    }

    final month = _months[local.month - 1];
    if (local.year == reference.year) {
      return '$month ${local.day}';
    }
    return '$month ${local.day}, ${local.year}';
  }

  /// Formats a [DateTime] as 24-hour `HH:mm` in local time.
  static String formatTime24h(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Formats a [DateTime] as `dd MMM yyyy, HH:mm` in local time.
  static String formatFullDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final month = _months[local.month - 1];
    return '$dd $month ${local.year}, ${formatTime24h(local)}';
  }

  /// Formats a relative time string such as `Just now`, `5m ago`, `2h ago`,
  /// or falls back to [formatMessageTimestamp] after 7 days.
  static String formatRelativeTime(DateTime utcTime, {DateTime? now}) {
    final local = utcTime.toLocal();
    final reference = (now ?? DateTime.now()).toLocal();
    final diff = reference.difference(local);

    if (diff.isNegative || diff.inSeconds < 60) {
      return 'Just now';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    }
    return formatMessageTimestamp(utcTime, now: reference);
  }
}
