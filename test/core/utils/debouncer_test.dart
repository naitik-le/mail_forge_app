import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/core/utils/debouncer.dart';

void main() {
  group('Debouncer', () {
    test('coalesces rapid calls into a single execution', () async {
      var callCount = 0;
      final debouncer = Debouncer(delay: const Duration(milliseconds: 30));

      debouncer.run(() => callCount++);
      debouncer.run(() => callCount++);
      debouncer.run(() => callCount++);

      expect(debouncer.isActive, isTrue);
      expect(callCount, 0);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(callCount, 1);
      expect(debouncer.isActive, isFalse);
      debouncer.dispose();
    });

    test('cancel prevents pending callback from running', () async {
      var called = false;
      final debouncer = Debouncer(delay: const Duration(milliseconds: 30));

      debouncer.run(() => called = true);
      debouncer.cancel();

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(called, isFalse);
      expect(debouncer.isActive, isFalse);
    });
  });
}
