import 'package:flutter_test/flutter_test.dart';

import 'package:pomohabits/features/insights/aggregate_duration.dart';
import 'package:pomohabits/l10n/app_localizations_en.dart';
import 'package:pomohabits/l10n/app_localizations_pl.dart';

void main() {
  group('formatAggregateDuration', () {
    final en = AppLocalizationsEn();
    final pl = AppLocalizationsPl();

    test('zero duration', () {
      expect(formatAggregateDuration(Duration.zero, en), '0 min');
      expect(formatAggregateDuration(Duration.zero, pl), '0 min');
    });

    test('1 second renders as seconds, not 0 min', () {
      expect(formatAggregateDuration(const Duration(seconds: 1), en), '1 s');
      expect(formatAggregateDuration(const Duration(seconds: 1), pl), '1 s');
    });

    test('59 seconds renders as seconds, not 0 min', () {
      expect(formatAggregateDuration(const Duration(seconds: 59), en), '59 s');
      expect(formatAggregateDuration(const Duration(seconds: 59), pl), '59 s');
    });

    test('exactly 60 seconds renders as 1 min, not seconds', () {
      expect(formatAggregateDuration(const Duration(seconds: 60), en), '1 min');
      expect(formatAggregateDuration(const Duration(seconds: 60), pl), '1 min');
    });

    test('under an hour shows minutes only', () {
      expect(
        formatAggregateDuration(const Duration(minutes: 25), en),
        '25 min',
      );
      expect(
        formatAggregateDuration(const Duration(minutes: 25), pl),
        '25 min',
      );
    });

    test('exactly one hour shows hours and minutes', () {
      expect(
        formatAggregateDuration(const Duration(hours: 1), en),
        '1 h 0 min',
      );
      expect(
        formatAggregateDuration(const Duration(hours: 1), pl),
        '1 godz. 0 min',
      );
    });

    test('multi-hour duration shows hours and remaining minutes', () {
      expect(
        formatAggregateDuration(const Duration(hours: 2, minutes: 15), en),
        '2 h 15 min',
      );
      expect(
        formatAggregateDuration(const Duration(hours: 2, minutes: 15), pl),
        '2 godz. 15 min',
      );
    });

    test(
      'a value well past formatRemaining\'s 99:59 clamp is not capped',
      () {
        // 12 x 25-minute sessions = 5 hours, the scenario from the bug
        // report: formatRemaining would clamp this to "99:59".
        const total = Duration(minutes: 12 * 25);
        expect(formatAggregateDuration(total, en), '5 h 0 min');
        expect(formatAggregateDuration(total, pl), '5 godz. 0 min');
      },
    );
  });
}
