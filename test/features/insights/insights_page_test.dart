import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/data/focus_session_record.dart';
import 'package:pomohabits/data/habit.dart';
import 'package:pomohabits/data/habit_stat.dart';
import 'package:pomohabits/features/habits/habits_controller.dart';
import 'package:pomohabits/features/insights/insights_controller.dart';
import 'package:pomohabits/features/insights/presentation/insights_page.dart';
import 'package:pomohabits/l10n/app_localizations.dart';

// ---------------------------------------------------------------------------
// Test harness helpers
// ---------------------------------------------------------------------------

/// Pumps [InsightsPage] in a minimal [MaterialApp] with full l10n + Riverpod,
/// overriding all three async data sources it reads.
Future<void> _pumpInsightsPage(
  WidgetTester tester, {
  required AsyncValue<List<FocusSessionRecord>> sessionsValue,
  AsyncValue<List<Habit>> habitsValue = const AsyncData([]),
  AsyncValue<List<HabitStat>> statsValue = const AsyncData([]),
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        insightsSessionsProvider.overrideWith((ref) async {
          final value = sessionsValue;
          if (value is AsyncData<List<FocusSessionRecord>>) {
            return value.value;
          }
          if (value is AsyncError<List<FocusSessionRecord>>) {
            throw value.error;
          }
          return Completer<List<FocusSessionRecord>>().future;
        }),
        habitsListProvider.overrideWith((ref) async {
          final value = habitsValue;
          if (value is AsyncData<List<Habit>>) return value.value;
          if (value is AsyncError<List<Habit>>) throw value.error;
          return Completer<List<Habit>>().future;
        }),
        insightsHabitStatsProvider.overrideWith((ref) async {
          final value = statsValue;
          if (value is AsyncData<List<HabitStat>>) return value.value;
          if (value is AsyncError<List<HabitStat>>) throw value.error;
          return Completer<List<HabitStat>>().future;
        }),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: InsightsPage(),
      ),
    ),
  );
  await tester.pump();
}

Habit _habit({
  required String id,
  required String name,
}) {
  return Habit(
    id: id,
    name: name,
    category: HabitCategory.daily,
    applicableBreakWindow: HabitBreakWindow.both,
    alwaysShown: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  group('InsightsPage', () {
    testWidgets('sessions render newest-first', (tester) async {
      final newer = FocusSessionRecord(
        id: 'session-newer',
        startedAt: DateTime.utc(2026, 7, 20, 10),
        endedAt: DateTime.utc(2026, 7, 20, 10, 25),
        plannedSeconds: 1500,
        completed: true,
        focusTaskLabel: 'Newer session',
      );
      final older = FocusSessionRecord(
        id: 'session-older',
        startedAt: DateTime.utc(2026, 7, 19, 10),
        endedAt: DateTime.utc(2026, 7, 19, 10, 25),
        plannedSeconds: 1500,
        completed: true,
        focusTaskLabel: 'Older session',
      );

      // The repository already returns newest-first; the page must not
      // re-sort, so passing them in that order must render in that order.
      await _pumpInsightsPage(
        tester,
        sessionsValue: AsyncData([newer, older]),
      );
      await tester.pumpAndSettle();

      final newerPos = tester.getTopLeft(find.textContaining('Newer session'));
      final olderPos = tester.getTopLeft(find.textContaining('Older session'));
      expect(newerPos.dy, lessThan(olderPos.dy));
    });

    testWidgets('completed and ended-early rows are distinguishable',
        (tester) async {
      final completed = FocusSessionRecord(
        id: 'session-completed',
        startedAt: DateTime.utc(2026, 7, 20, 10),
        endedAt: DateTime.utc(2026, 7, 20, 10, 25),
        plannedSeconds: 1500,
        completed: true,
      );
      final endedEarly = FocusSessionRecord(
        id: 'session-ended-early',
        startedAt: DateTime.utc(2026, 7, 19, 10),
        endedAt: DateTime.utc(2026, 7, 19, 10, 5),
        plannedSeconds: 1500,
        completed: false,
      );

      await _pumpInsightsPage(
        tester,
        sessionsValue: AsyncData([completed, endedEarly]),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.timelapse), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Ended early'), findsOneWidget);
    });

    testWidgets('a null label renders no label widget', (tester) async {
      final labeled = FocusSessionRecord(
        id: 'session-labeled',
        startedAt: DateTime.utc(2026, 7, 20, 10),
        endedAt: DateTime.utc(2026, 7, 20, 10, 25),
        plannedSeconds: 1500,
        completed: true,
        focusTaskLabel: 'Deep work',
      );
      final unlabeled = FocusSessionRecord(
        id: 'session-unlabeled',
        startedAt: DateTime.utc(2026, 7, 19, 10),
        endedAt: DateTime.utc(2026, 7, 19, 10, 25),
        plannedSeconds: 1500,
        completed: true,
      );

      await _pumpInsightsPage(
        tester,
        sessionsValue: AsyncData([labeled, unlabeled]),
      );
      await tester.pumpAndSettle();

      // Exactly one "Task: ..." widget renders -- for the labeled session
      // only. The unlabeled session contributes none.
      expect(find.textContaining('Task:'), findsOneWidget);
      expect(find.text('Task: Deep work'), findsOneWidget);
    });

    testWidgets(
        'a never-completed habit renders a never string and no zero count',
        (tester) async {
      await _pumpInsightsPage(
        tester,
        sessionsValue: const AsyncData([]),
        habitsValue: AsyncData([_habit(id: 'habit-1', name: 'Drink water')]),
        statsValue: const AsyncData([]), // no stat row for habit-1
      );
      await tester.pumpAndSettle();

      // Drop-zero-counts rule (matches habits_page's _HabitTile): "Completed:
      // 0" is noise, so a never-completed habit shows nothing for the count.
      expect(find.text('Completed: 0'), findsNothing);
      expect(find.text('Never completed'), findsOneWidget);
    });

    testWidgets('a completed habit renders its non-zero count', (tester) async {
      await _pumpInsightsPage(
        tester,
        sessionsValue: const AsyncData([]),
        habitsValue: AsyncData([_habit(id: 'habit-1', name: 'Drink water')]),
        statsValue: AsyncData([
          HabitStat(
            habitId: 'habit-1',
            completionCount: 3,
            lastCompletedAt: DateTime.utc(2026, 7, 20),
          ),
        ]),
      );
      await tester.pumpAndSettle();

      expect(find.text('Completed: 3'), findsOneWidget);
    });

    testWidgets('empty history renders the empty state', (tester) async {
      await _pumpInsightsPage(
        tester,
        sessionsValue: const AsyncData([]),
      );
      await tester.pumpAndSettle();

      expect(find.text('No focus sessions yet.'), findsOneWidget);
    });

    testWidgets('error state renders', (tester) async {
      await _pumpInsightsPage(
        tester,
        sessionsValue: AsyncError(Exception('boom'), StackTrace.empty),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load focus sessions.'), findsOneWidget);
    });
  });
}
