import '../../data/focus_session_record.dart';

/// One label bucket of [FocusSessionRecord]s plus its aggregates.
///
/// [label] is `null` for the bucket that collects sessions with no
/// `focusTaskLabel`; the presentation layer renders that bucket with a
/// localized "no label" string.
class SessionGroup {
  const SessionGroup({required this.label, required this.sessions});

  final String? label;

  /// Sessions in this group, in the order the repository returned them
  /// (newest first).
  final List<FocusSessionRecord> sessions;

  int get sessionCount => sessions.length;

  int get completedCount => sessions.where((s) => s.completed).length;

  Duration get totalElapsed =>
      sessions.fold(Duration.zero, (total, s) => total + s.elapsed);

  DateTime get mostRecentStartedAt =>
      sessions.map((s) => s.startedAt).reduce((a, b) => a.isAfter(b) ? a : b);
}

/// Folds [sessions] into one [SessionGroup] per distinct `focusTaskLabel`
/// (null labels share a single group), sorted by each group's most recent
/// session, descending.
List<SessionGroup> groupSessionsByLabel(List<FocusSessionRecord> sessions) {
  final byLabel = <String?, List<FocusSessionRecord>>{};
  for (final session in sessions) {
    byLabel.putIfAbsent(session.focusTaskLabel, () => []).add(session);
  }

  final groups = [
    for (final entry in byLabel.entries)
      SessionGroup(label: entry.key, sessions: entry.value),
  ];
  groups.sort((a, b) => b.mostRecentStartedAt.compareTo(a.mostRecentStartedAt));
  return groups;
}

/// A user-selectable time window for the insights summary.
enum InsightsRange {
  today,
  last7Days,
  last30Days,
  allTime,
}

/// Filters [sessions] to those falling within [range], relative to [now].
///
/// - [InsightsRange.today]: the local calendar day. `startedAt` is UTC (see
///   `FocusSessionRecord.startedAt`), so it is converted with `.toLocal()`
///   before the day-boundary comparison.
/// - [InsightsRange.last7Days] / [InsightsRange.last30Days]: rolling windows
///   ending at [now] (`now.subtract(Duration(days: N))`), not calendar
///   weeks/months, deliberately avoiding locale week-start bugs. The cutoff
///   instant itself is included (`!isBefore(cutoff)`).
/// - [InsightsRange.allTime]: no filter.
///
/// [now] is a parameter (not read internally) so this stays directly
/// unit-testable.
List<FocusSessionRecord> filterSessionsByRange(
  List<FocusSessionRecord> sessions,
  InsightsRange range, {
  required DateTime now,
}) {
  switch (range) {
    case InsightsRange.today:
      final today = DateTime(now.year, now.month, now.day);
      return [
        for (final session in sessions)
          if (_isSameLocalDay(session.startedAt, today)) session,
      ];
    case InsightsRange.last7Days:
      return _filterRolling(sessions, now, const Duration(days: 7));
    case InsightsRange.last30Days:
      return _filterRolling(sessions, now, const Duration(days: 30));
    case InsightsRange.allTime:
      return List.of(sessions);
  }
}

bool _isSameLocalDay(DateTime utcInstant, DateTime localDay) {
  final startedLocal = utcInstant.toLocal();
  final startedDay = DateTime(
    startedLocal.year,
    startedLocal.month,
    startedLocal.day,
  );
  return startedDay == localDay;
}

List<FocusSessionRecord> _filterRolling(
  List<FocusSessionRecord> sessions,
  DateTime now,
  Duration window,
) {
  final cutoff = now.subtract(window);
  return [
    for (final session in sessions)
      if (!session.startedAt.toLocal().isBefore(cutoff)) session,
  ];
}

/// Total focus time and session count for [range], relative to [now].
class SessionSummary {
  const SessionSummary({
    required this.range,
    required this.sessionCount,
    required this.totalElapsed,
  });

  final InsightsRange range;
  final int sessionCount;
  final Duration totalElapsed;
}

/// Pure fold over [sessions] restricted to [range]; [now] is a parameter
/// (not read internally) so this stays directly unit-testable.
SessionSummary computeSessionSummary(
  List<FocusSessionRecord> sessions, {
  required InsightsRange range,
  required DateTime now,
}) {
  final filtered = filterSessionsByRange(sessions, range, now: now);
  final totalElapsed = filtered.fold(
    Duration.zero,
    (total, session) => total + session.elapsed,
  );

  return SessionSummary(
    range: range,
    sessionCount: filtered.length,
    totalElapsed: totalElapsed,
  );
}
