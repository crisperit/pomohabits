import 'package:flutter_test/flutter_test.dart';

import 'package:pomohabits/data/focus_session_record.dart';
import 'package:pomohabits/features/insights/session_grouping.dart';

FocusSessionRecord _session({
  required String id,
  required DateTime startedAt,
  required Duration elapsed,
  bool completed = true,
  String? focusTaskLabel,
}) {
  return FocusSessionRecord(
    id: id,
    startedAt: startedAt,
    endedAt: startedAt.add(elapsed),
    plannedSeconds: elapsed.inSeconds,
    completed: completed,
    focusTaskLabel: focusTaskLabel,
  );
}

void main() {
  group('groupSessionsByLabel', () {
    test('folds multiple sessions sharing a label into one group', () {
      final sessions = [
        _session(
          id: '1',
          startedAt: DateTime.utc(2026, 7, 20, 10),
          elapsed: const Duration(minutes: 25),
          focusTaskLabel: 'Deep work',
        ),
        _session(
          id: '2',
          startedAt: DateTime.utc(2026, 7, 21, 10),
          elapsed: const Duration(minutes: 10),
          focusTaskLabel: 'Deep work',
        ),
      ];

      final groups = groupSessionsByLabel(sessions);

      expect(groups, hasLength(1));
      expect(groups.single.label, 'Deep work');
      expect(groups.single.sessionCount, 2);
    });

    test('buckets null labels together into one group', () {
      final sessions = [
        _session(
          id: '1',
          startedAt: DateTime.utc(2026, 7, 20, 10),
          elapsed: const Duration(minutes: 25),
        ),
        _session(
          id: '2',
          startedAt: DateTime.utc(2026, 7, 21, 10),
          elapsed: const Duration(minutes: 10),
        ),
      ];

      final groups = groupSessionsByLabel(sessions);

      expect(groups, hasLength(1));
      expect(groups.single.label, isNull);
      expect(groups.single.sessionCount, 2);
    });

    test('orders groups by most recent session, descending', () {
      final sessions = [
        _session(
          id: 'old-a',
          startedAt: DateTime.utc(2026, 7, 1, 10),
          elapsed: const Duration(minutes: 25),
          focusTaskLabel: 'Older label',
        ),
        _session(
          id: 'new-b',
          startedAt: DateTime.utc(2026, 7, 20, 10),
          elapsed: const Duration(minutes: 25),
          focusTaskLabel: 'Newer label',
        ),
      ];

      final groups = groupSessionsByLabel(sessions);

      expect(groups.map((g) => g.label), ['Newer label', 'Older label']);
    });

    test('computes total elapsed, session count, and completed count', () {
      final sessions = [
        _session(
          id: '1',
          startedAt: DateTime.utc(2026, 7, 20, 10),
          elapsed: const Duration(minutes: 25),
          completed: true,
          focusTaskLabel: 'Deep work',
        ),
        _session(
          id: '2',
          startedAt: DateTime.utc(2026, 7, 21, 10),
          elapsed: const Duration(minutes: 10),
          completed: false,
          focusTaskLabel: 'Deep work',
        ),
        _session(
          id: '3',
          startedAt: DateTime.utc(2026, 7, 22, 10),
          elapsed: const Duration(minutes: 5),
          completed: true,
          focusTaskLabel: 'Deep work',
        ),
      ];

      final group = groupSessionsByLabel(sessions).single;

      expect(group.sessionCount, 3);
      expect(group.completedCount, 2);
      expect(group.totalElapsed, const Duration(minutes: 40));
      expect(group.mostRecentStartedAt, DateTime.utc(2026, 7, 22, 10));
    });
  });

  group('filterSessionsByRange', () {
    test('today keeps only sessions on the local calendar day', () {
      final now = DateTime(2026, 7, 20, 15);
      final sessions = [
        _session(
          id: 'today',
          startedAt: DateTime(2026, 7, 20, 9),
          elapsed: const Duration(minutes: 25),
        ),
        _session(
          id: 'yesterday',
          startedAt: DateTime(2026, 7, 19, 9),
          elapsed: const Duration(minutes: 10),
        ),
      ];

      final filtered =
          filterSessionsByRange(sessions, InsightsRange.today, now: now);

      expect(filtered.map((s) => s.id), ['today']);
    });

    test(
      'today converts a UTC startedAt to local before comparing the '
      'calendar day',
      () {
        // FocusSessionRecord.startedAt is UTC in production (see
        // lib/data/focus_session_record.dart), and filterSessionsByRange
        // calls .toLocal() on it. This proves that conversion does real
        // work by picking a `startedAt` whose UTC calendar day differs from
        // its local one.
        final offset = DateTime.now().timeZoneOffset;
        if (offset == Duration.zero) {
          // The test host's local timezone is UTC, so `.toLocal()` is a
          // no-op here and any UTC-vs-local day-boundary case would be
          // vacuous. Skip explicitly rather than assert nothing.
          return;
        }

        final now = DateTime(2026, 7, 20, 12);
        // Pick the local instant right at the edge of "today" -- whichever
        // edge pushes it into a DIFFERENT UTC calendar day once converted --
        // so the resulting UTC `startedAt` only lands back on "today" if
        // filterSessionsByRange actually calls `.toLocal()`.
        final edgeLocal = offset.isNegative
            ? DateTime(2026, 7, 20, 23, 59)
            : DateTime(2026, 7, 20, 0, 1);
        final startedAtUtc = edgeLocal.toUtc();
        // Sanity check: this fixture only proves anything if the UTC and
        // local calendar days genuinely differ.
        expect(startedAtUtc.day, isNot(20));

        final filtered = filterSessionsByRange(
          [
            _session(
              id: 'boundary',
              startedAt: startedAtUtc,
              elapsed: const Duration(minutes: 10),
            ),
          ],
          InsightsRange.today,
          now: now,
        );

        expect(filtered.map((s) => s.id), ['boundary']);
      },
    );

    test(
      'last7Days includes exactly the last 7 days, not a calendar week',
      () {
        final now = DateTime(2026, 7, 20, 12);
        final sessions = [
          // Exactly 7 days back from `now`: the cutoff instant itself is
          // included (not before the cutoff).
          _session(
            id: 'seven-days-ago',
            startedAt: DateTime(2026, 7, 13, 12),
            elapsed: const Duration(minutes: 15),
          ),
          // One minute past the cutoff: just outside the rolling window,
          // excluded.
          _session(
            id: 'eight-days-ago',
            startedAt: DateTime(2026, 7, 13, 11, 59),
            elapsed: const Duration(minutes: 20),
          ),
        ];

        final filtered = filterSessionsByRange(
          sessions,
          InsightsRange.last7Days,
          now: now,
        );

        expect(filtered.map((s) => s.id), ['seven-days-ago']);
      },
    );

    test(
      'last30Days includes exactly the last 30 days, not a calendar month',
      () {
        final now = DateTime(2026, 7, 20, 12);
        final sessions = [
          // Exactly 30 days back from `now`: the cutoff instant itself is
          // included (not before the cutoff).
          _session(
            id: 'thirty-days-ago',
            startedAt: DateTime(2026, 6, 20, 12),
            elapsed: const Duration(minutes: 15),
          ),
          // One minute past the cutoff: just outside the rolling window,
          // excluded.
          _session(
            id: 'thirty-one-days-ago',
            startedAt: DateTime(2026, 6, 20, 11, 59),
            elapsed: const Duration(minutes: 20),
          ),
        ];

        final filtered = filterSessionsByRange(
          sessions,
          InsightsRange.last30Days,
          now: now,
        );

        expect(filtered.map((s) => s.id), ['thirty-days-ago']);
      },
    );

    test('allTime applies no filter', () {
      final now = DateTime(2026, 7, 20, 12);
      final sessions = [
        _session(
          id: 'ancient',
          startedAt: DateTime(2020, 1, 1),
          elapsed: const Duration(minutes: 15),
        ),
        _session(
          id: 'recent',
          startedAt: DateTime(2026, 7, 20, 9),
          elapsed: const Duration(minutes: 20),
        ),
      ];

      final filtered = filterSessionsByRange(
        sessions,
        InsightsRange.allTime,
        now: now,
      );

      expect(filtered.map((s) => s.id), ['ancient', 'recent']);
    });

    test('returns an empty list for an empty input, for every range', () {
      final now = DateTime(2026, 7, 20, 12);

      for (final range in InsightsRange.values) {
        expect(filterSessionsByRange([], range, now: now), isEmpty);
      }
    });
  });

  group('computeSessionSummary', () {
    test('reports sessionCount, totalElapsed, and the requested range', () {
      final now = DateTime(2026, 7, 20, 18);
      final sessions = [
        _session(
          id: 'a',
          startedAt: DateTime(2026, 7, 20, 8),
          elapsed: const Duration(minutes: 25),
        ),
        _session(
          id: 'b',
          startedAt: DateTime(2026, 7, 20, 12),
          elapsed: const Duration(minutes: 25),
        ),
        _session(
          id: 'c',
          startedAt: DateTime(2026, 7, 18, 12),
          elapsed: const Duration(minutes: 10),
        ),
      ];

      final today = computeSessionSummary(
        sessions,
        range: InsightsRange.today,
        now: now,
      );
      expect(today.range, InsightsRange.today);
      expect(today.sessionCount, 2);
      expect(today.totalElapsed, const Duration(minutes: 50));

      final last7Days = computeSessionSummary(
        sessions,
        range: InsightsRange.last7Days,
        now: now,
      );
      expect(last7Days.sessionCount, 3);
      expect(last7Days.totalElapsed, const Duration(minutes: 60));
    });

    test('reports zero totals for an empty session list', () {
      final summary = computeSessionSummary(
        [],
        range: InsightsRange.allTime,
        now: DateTime(2026, 7, 20),
      );

      expect(summary.sessionCount, 0);
      expect(summary.totalElapsed, Duration.zero);
    });
  });
}
