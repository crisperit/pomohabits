import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/focus_session_record.dart';
import '../../data/habit_stat.dart';
import '../../data/insights_repository.dart';

/// The signed-in user's recorded focus sessions, newest first (server-sorted).
final insightsSessionsProvider =
    FutureProvider<List<FocusSessionRecord>>((ref) {
  return ref.watch(insightsRepositoryProvider).fetchSessions(limit: 100);
});

/// Per-habit all-time completion count and last-completed timestamp.
final insightsHabitStatsProvider = FutureProvider<List<HabitStat>>((ref) {
  return ref.watch(insightsRepositoryProvider).fetchHabitStats();
});
