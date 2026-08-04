import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/focus_session_record.dart';
import '../../data/habit_stat.dart';
import '../../data/insights_repository.dart';
import 'session_grouping.dart' show InsightsRange;

/// The signed-in user's recorded focus sessions, newest first (server-sorted).
///
/// ponytail: `limit: 100` caps every client-side aggregate derived from this
/// (grouping, today/7-day summary) at the last 100 sessions -- silently
/// wrong for a heavier user. insightsSessionsCeilingNote on the Insights
/// page makes that honest instead of hiding it. Upgrade path: move the
/// aggregation into a dedicated RPC that scans the full history server-side.
final insightsSessionsProvider = FutureProvider<List<FocusSessionRecord>>((
  ref,
) {
  return ref.watch(insightsRepositoryProvider).fetchSessions(limit: 100);
});

/// Per-habit all-time completion count and last-completed timestamp.
final insightsHabitStatsProvider = FutureProvider<List<HabitStat>>((ref) {
  return ref.watch(insightsRepositoryProvider).fetchHabitStats();
});

/// The user-selected time window driving the Insights summary and session
/// list. Defaults to [InsightsRange.today], matching the page's original
/// (pre-selectable) default.
class InsightsRangeController extends Notifier<InsightsRange> {
  @override
  InsightsRange build() => InsightsRange.today;

  void select(InsightsRange range) {
    state = range;
  }
}

final insightsRangeProvider =
    NotifierProvider<InsightsRangeController, InsightsRange>(
  InsightsRangeController.new,
);
