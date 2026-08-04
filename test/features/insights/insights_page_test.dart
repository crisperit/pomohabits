import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/data/focus_session_record.dart';
import 'package:pomohabits/data/habit.dart';
import 'package:pomohabits/data/habit_stat.dart';
import 'package:pomohabits/features/habits/habits_controller.dart';
import 'package:pomohabits/features/insights/insights_controller.dart';
import 'package:pomohabits/features/insights/presentation/insights_page.dart';
import 'package:pomohabits/features/insights/session_grouping.dart' show InsightsRange;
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

Habit _habit({required String id, required String name}) {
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

/// Switches from the (default) sessions tab to the habits tab. Habit rows
/// don't render until this tab is selected.
Future<void> _selectHabitsTab(WidgetTester tester) async {
  await tester.tap(find.text('Habits'));
  await tester.pumpAndSettle();
}

/// Switches the range selector from the default (Today) to All time, so
/// fixed-date fixtures far outside the rolling windows still show up.
Future<void> _selectAllTimeRange(WidgetTester tester) async {
  await tester.tap(find.text('All time'));
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  group('InsightsPage', () {
    testWidgets('session groups render newest-first', (tester) async {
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

      // Each label gets its own group; groups sort by their most recent
      // session, so passing newer/older in that order must render in that
      // order even though the page itself does not re-sort the raw list.
      // Both sessions are fixed past dates, outside the default Today range.
      await _pumpInsightsPage(tester, sessionsValue: AsyncData([newer, older]));
      await tester.pumpAndSettle();
      await _selectAllTimeRange(tester);

      final newerPos = tester.getTopLeft(find.text('Newer session'));
      final olderPos = tester.getTopLeft(find.text('Older session'));
      expect(newerPos.dy, lessThan(olderPos.dy));
    });

    testWidgets(
      'a session group collapses to its aggregate and expands to individual sessions',
      (tester) async {
        final completed = FocusSessionRecord(
          id: 'session-completed',
          startedAt: DateTime.utc(2026, 7, 20, 10),
          endedAt: DateTime.utc(2026, 7, 20, 10, 25),
          plannedSeconds: 1500,
          completed: true,
          focusTaskLabel: 'Deep work',
        );
        final endedEarly = FocusSessionRecord(
          id: 'session-ended-early',
          startedAt: DateTime.utc(2026, 7, 19, 10),
          endedAt: DateTime.utc(2026, 7, 19, 10, 5),
          plannedSeconds: 1500,
          completed: false,
          focusTaskLabel: 'Deep work',
        );

        await _pumpInsightsPage(
          tester,
          sessionsValue: AsyncData([completed, endedEarly]),
        );
        await tester.pumpAndSettle();
        await _selectAllTimeRange(tester);

        // Collapsed: the group's aggregate is visible as a single metadata
        // line (not four stacked ones), individual session rows are not.
        expect(find.text('Deep work'), findsOneWidget);
        expect(
          find.textContaining('Sessions: 2 · Completed: 1'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.check_circle), findsNothing);
        expect(find.byIcon(Icons.timelapse), findsNothing);

        await tester.tap(find.text('Deep work'));
        await tester.pumpAndSettle();

        // Expanded: both individual sessions render via the existing
        // _SessionTile, so completed and ended-early rows are distinguishable.
        expect(find.byIcon(Icons.check_circle), findsOneWidget);
        expect(find.byIcon(Icons.timelapse), findsOneWidget);
        expect(find.text('Completed'), findsOneWidget);
        expect(find.text('Ended early'), findsOneWidget);
      },
    );

    testWidgets(
      'expanded group state follows the group, not its list position, '
      'across a recency-sort reorder',
      (tester) async {
        final sessionA = FocusSessionRecord(
          id: 'session-a',
          startedAt: DateTime.utc(2026, 7, 18, 10),
          endedAt: DateTime.utc(2026, 7, 18, 10, 25),
          plannedSeconds: 1500,
          completed: true,
          focusTaskLabel: 'Group A',
        );

        // A mutable data source so a re-pump can change the underlying
        // sessions without rebuilding the widget tree from scratch --
        // matching how a real pull-to-refresh delivers a re-sorted list.
        final sessionsData = StateProvider<List<FocusSessionRecord>>(
          (ref) => [
            FocusSessionRecord(
              id: 'session-b',
              startedAt: DateTime.utc(2026, 7, 20, 10),
              endedAt: DateTime.utc(2026, 7, 20, 10, 25),
              plannedSeconds: 1500,
              completed: true,
              focusTaskLabel: 'Group B',
            ),
            sessionA,
          ],
        );

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              insightsSessionsProvider.overrideWith(
                (ref) async => ref.watch(sessionsData),
              ),
              habitsListProvider.overrideWith((ref) async => const []),
              insightsHabitStatsProvider.overrideWith((ref) async => const []),
              sharedPreferencesProvider.overrideWithValue(prefs),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: InsightsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Both fixed-date sessions are outside the default Today range.
        await _selectAllTimeRange(tester);

        // Group B is newest, so it renders first; Group A is second, i.e.
        // NOT first. Expand Group A.
        await tester.tap(find.text('Group A'));
        await tester.pumpAndSettle();
        expect(find.text('Task: Group A'), findsOneWidget);

        // Group B becomes the OLDER group -- Group A's sort position moves
        // from second to first -- without touching Group A's own sessions.
        final container = ProviderScope.containerOf(
          tester.element(find.byType(InsightsPage)),
        );
        container.read(sessionsData.notifier).state = [
          FocusSessionRecord(
            id: 'session-b',
            startedAt: DateTime.utc(2026, 7, 10, 10),
            endedAt: DateTime.utc(2026, 7, 10, 10, 25),
            plannedSeconds: 1500,
            completed: true,
            focusTaskLabel: 'Group B',
          ),
          sessionA,
        ];
        await tester.pumpAndSettle();

        // Group A must STILL be expanded -- keyed by label, not position.
        expect(find.text('Task: Group A'), findsOneWidget);
      },
    );

    testWidgets('a null label groups under the localized no-label bucket', (
      tester,
    ) async {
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
      await _selectAllTimeRange(tester);

      // Two groups collapsed: the labeled one and the localized "No label"
      // bucket for the null-label session.
      expect(find.text('Deep work'), findsOneWidget);
      expect(find.text('No label'), findsOneWidget);
      expect(find.textContaining('Task:'), findsNothing);

      await tester.tap(find.text('Deep work'));
      await tester.pumpAndSettle();

      // Expanded: exactly one "Task: ..." widget renders -- for the
      // labeled session only.
      expect(find.textContaining('Task:'), findsOneWidget);
      expect(find.text('Task: Deep work'), findsOneWidget);
    });

    testWidgets('sessions tab discloses the 100-session ceiling once it is '
        'actually reached', (tester) async {
      final sessions = [
        for (var i = 0; i < 100; i++)
          FocusSessionRecord(
            id: 'session-$i',
            startedAt: DateTime.utc(2026, 7, 20, 10).add(Duration(minutes: i)),
            endedAt: DateTime.utc(
              2026,
              7,
              20,
              10,
              25,
            ).add(Duration(minutes: i)),
            plannedSeconds: 1500,
            completed: true,
          ),
      ];

      await _pumpInsightsPage(tester, sessionsValue: AsyncData(sessions));
      await tester.pumpAndSettle();
      // The fetched 100 sessions are past-dated, outside the default Today
      // range -- the ceiling gate is about the fetched set, not the
      // filtered/displayed one, but it only renders once there's a list to
      // attach it to.
      await _selectAllTimeRange(tester);

      expect(
        find.text('Aggregates are based on your last 100 recorded sessions.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'the ceiling note stays hidden when the session count is below the cap',
      (tester) async {
        final session = FocusSessionRecord(
          id: 'session-1',
          startedAt: DateTime.utc(2026, 7, 20, 10),
          endedAt: DateTime.utc(2026, 7, 20, 10, 25),
          plannedSeconds: 1500,
          completed: true,
        );

        await _pumpInsightsPage(tester, sessionsValue: AsyncData([session]));
        await tester.pumpAndSettle();
        await _selectAllTimeRange(tester);

        expect(
          find.text(
            'Aggregates are based on your last 100 recorded sessions.',
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'switching the range updates both the summary and the visible '
      'session list',
      (tester) async {
        final now = DateTime.now();
        final todaySession = FocusSessionRecord(
          id: 'today-session',
          startedAt: now.subtract(const Duration(minutes: 30)),
          endedAt: now.subtract(const Duration(minutes: 5)),
          plannedSeconds: 1500,
          completed: true,
          focusTaskLabel: 'Today task',
        );
        // Outside Today and the rolling 7-day window, but inside 30 days.
        final oldStartedAt = now.subtract(const Duration(days: 10));
        final oldSession = FocusSessionRecord(
          id: 'old-session',
          startedAt: oldStartedAt,
          endedAt: oldStartedAt.add(const Duration(minutes: 25)),
          plannedSeconds: 1500,
          completed: true,
          focusTaskLabel: 'Old task',
        );

        await _pumpInsightsPage(
          tester,
          sessionsValue: AsyncData([todaySession, oldSession]),
        );
        await tester.pumpAndSettle();

        // Default range is Today: only the recent session counts and shows.
        expect(find.text('Today task'), findsOneWidget);
        expect(find.text('Old task'), findsNothing);
        expect(find.text('Time: 25 min · Sessions: 1'), findsOneWidget);

        // Switch to 30 days: both sessions now count and show.
        await tester.tap(find.text('30 days'));
        await tester.pumpAndSettle();

        expect(find.text('Today task'), findsOneWidget);
        expect(find.text('Old task'), findsOneWidget);
        expect(find.text('Time: 50 min · Sessions: 2'), findsOneWidget);
      },
    );

    testWidgets(
      'summary strip stacks the range selector above the totals at the '
      'app minimum window width, instead of squeezing both into one row',
      (tester) async {
        // Matches the Linux/Windows/macOS minimumSize in main.dart -- the
        // narrowest width the summary strip must still be readable at.
        tester.view.physicalSize = const Size(480, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final session = FocusSessionRecord(
          id: 'session-1',
          startedAt: now.subtract(const Duration(minutes: 30)),
          endedAt: now.subtract(const Duration(minutes: 5)),
          plannedSeconds: 1500,
          completed: true,
        );

        await _pumpInsightsPage(tester, sessionsValue: AsyncData([session]));
        await tester.pumpAndSettle();

        final selector = find.byType(SegmentedButton<InsightsRange>);
        final totals = find.text('Time: 25 min · Sessions: 1');
        expect(selector, findsOneWidget);
        expect(totals, findsOneWidget);

        // Stacked, not side-by-side: the totals text starts at or below the
        // selector's bottom edge instead of sharing its row, which is what
        // gave the totals enough width to render instead of being squeezed
        // toward an ellipsis.
        final selectorBottom = tester.getBottomLeft(selector).dy;
        final totalsTop = tester.getTopLeft(totals).dy;
        expect(totalsTop, greaterThanOrEqualTo(selectorBottom));
      },
    );

    testWidgets(
      'sessions exist but none fall in the selected range shows a distinct '
      'empty message',
      (tester) async {
        final oldSession = FocusSessionRecord(
          id: 'old-session',
          startedAt: DateTime.utc(2026, 1, 1, 10),
          endedAt: DateTime.utc(2026, 1, 1, 10, 25),
          plannedSeconds: 1500,
          completed: true,
          focusTaskLabel: 'Old task',
        );

        await _pumpInsightsPage(
          tester,
          sessionsValue: AsyncData([oldSession]),
        );
        await tester.pumpAndSettle();

        // Distinct from insightsSessionsEmpty ("no sessions yet") -- history
        // exists, just not within Today, the default range.
        expect(find.text('No focus sessions in this range.'), findsOneWidget);
        expect(find.text('No focus sessions yet.'), findsNothing);
      },
    );

    testWidgets(
      'a session group renders one compact metadata line instead of four '
      'stacked ones',
      (tester) async {
        final now = DateTime.now();
        final session = FocusSessionRecord(
          id: 'session-1',
          startedAt: now.subtract(const Duration(minutes: 30)),
          endedAt: now.subtract(const Duration(minutes: 5)),
          plannedSeconds: 1500,
          completed: true,
          focusTaskLabel: 'Deep work',
        );

        await _pumpInsightsPage(tester, sessionsValue: AsyncData([session]));
        await tester.pumpAndSettle();

        // Time, session count, and completed count all joined on one line
        // (the trailing last-session timestamp follows, untested here since
        // its exact formatting is covered by DateFormat, not this page).
        expect(
          find.textContaining('Time: 25 min · Sessions: 1 · Completed: 1 ·'),
          findsOneWidget,
        );
      },
    );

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
        await _selectHabitsTab(tester);

        // Drop-zero-counts rule (matches habits_page's _HabitTile): "Completed:
        // 0" is noise, so a never-completed habit shows nothing for the count.
        expect(find.text('Completed: 0'), findsNothing);
        expect(find.text('Never completed'), findsOneWidget);
      },
    );

    testWidgets(
      'a failed stats fetch still renders habits via the never-completed '
      'fallback, without surfacing the habits error message',
      (tester) async {
        await _pumpInsightsPage(
          tester,
          sessionsValue: const AsyncData([]),
          habitsValue: AsyncData([_habit(id: 'habit-1', name: 'Drink water')]),
          statsValue: AsyncError(Exception('boom'), StackTrace.empty),
        );
        await tester.pumpAndSettle();
        await _selectHabitsTab(tester);

        expect(find.text('Never completed'), findsOneWidget);
        expect(find.text('Could not load habits.'), findsNothing);
      },
    );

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
      await _selectHabitsTab(tester);

      expect(find.text('Completed: 3'), findsOneWidget);
    });

    testWidgets('empty history renders the empty state', (tester) async {
      await _pumpInsightsPage(tester, sessionsValue: const AsyncData([]));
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

    testWidgets('habits error state renders after selecting the habits tab', (
      tester,
    ) async {
      await _pumpInsightsPage(
        tester,
        sessionsValue: const AsyncData([]),
        habitsValue: AsyncError(Exception('boom'), StackTrace.empty),
      );
      await tester.pumpAndSettle();
      await _selectHabitsTab(tester);

      expect(find.text('Could not load habits.'), findsOneWidget);
    });
  });
}
