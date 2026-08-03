import 'package:flutter_test/flutter_test.dart';

import 'package:pomohabits/features/focus/focus_session.dart';

// ---------------------------------------------------------------------------
// formatRemaining unit tests
//
// Moved out of the former focus_page_test.dart (S-14/cert-builder-phase-2
// deleted the standalone FocusPage screen): formatRemaining is a pure
// function on FocusSessionState's home file, not a widget, so it gets its
// own plain (non-widget) test file rather than living inside a screen test.
// ---------------------------------------------------------------------------

void main() {
  group('formatRemaining', () {
    test('formats 25 minutes as 25:00', () {
      expect(formatRemaining(const Duration(minutes: 25)), '25:00');
    });

    test('formats 5 minutes 9 seconds as 05:09', () {
      expect(formatRemaining(const Duration(minutes: 5, seconds: 9)), '05:09');
    });

    test('formats zero as 00:00', () {
      expect(formatRemaining(Duration.zero), '00:00');
    });

    test('formats 1 second as 00:01', () {
      expect(formatRemaining(const Duration(seconds: 1)), '00:01');
    });

    test('formats 59 seconds as 00:59', () {
      expect(formatRemaining(const Duration(seconds: 59)), '00:59');
    });

    test('formats 1 minute exactly as 01:00', () {
      expect(formatRemaining(const Duration(minutes: 1)), '01:00');
    });

    test('formats 15 minutes as 15:00', () {
      expect(formatRemaining(const Duration(minutes: 15)), '15:00');
    });
  });
}
