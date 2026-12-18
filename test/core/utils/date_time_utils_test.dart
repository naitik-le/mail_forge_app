import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/core/utils/date_time_utils.dart';

void main() {
  group('DateTimeUtils', () {
    final now = DateTime(2026, 12, 9, 14, 30);

    test('formats today as HH:mm', () {
      final today = DateTime(2026, 12, 9, 9, 5);
      expect(
        DateTimeUtils.formatMessageTimestamp(today, now: now),
        '09:05',
      );
    });

    test('formats yesterday as Yesterday', () {
      final yesterday = DateTime(2026, 12, 8, 22, 15);
      expect(
        DateTimeUtils.formatMessageTimestamp(yesterday, now: now),
        'Yesterday',
      );
    });

    test('formats same-year earlier date as MMM d', () {
      final earlier = DateTime(2026, 5, 3, 10, 0);
      expect(
        DateTimeUtils.formatMessageTimestamp(earlier, now: now),
        'May 3',
      );
    });

    test('formats previous-year date with year', () {
      final lastYear = DateTime(2025, 11, 18, 10, 0);
      expect(
        DateTimeUtils.formatMessageTimestamp(lastYear, now: now),
        'Nov 18, 2025',
      );
    });

    test('formats relative time accurately', () {
      expect(
        DateTimeUtils.formatRelativeTime(
          now.subtract(const Duration(seconds: 20)),
          now: now,
        ),
        'Just now',
      );
      expect(
        DateTimeUtils.formatRelativeTime(
          now.subtract(const Duration(minutes: 12)),
          now: now,
        ),
        '12m ago',
      );
      expect(
        DateTimeUtils.formatRelativeTime(
          now.subtract(const Duration(hours: 3)),
          now: now,
        ),
        '3h ago',
      );
      expect(
        DateTimeUtils.formatRelativeTime(
          now.subtract(const Duration(days: 2)),
          now: now,
        ),
        '2d ago',
      );
    });
  });
}
