/// Immutable model for one row of `habit_stats()`: an all-time completion
/// count and the last-completed timestamp for a single habit.
class HabitStat {
  const HabitStat({
    required this.habitId,
    required this.completionCount,
    this.lastCompletedAt,
  });

  final String habitId;
  final int completionCount;
  final DateTime? lastCompletedAt;

  factory HabitStat.fromRow(Map<String, dynamic> row) {
    return HabitStat(
      habitId: row['habit_id'] as String,
      // completion_count is a Postgres bigint; PostgREST can serialize it as
      // either a JSON number or a string, so parse whichever arrives.
      completionCount: switch (row['completion_count']) {
        final int v => v,
        final String v => int.parse(v),
        final v => v as int,
      },
      lastCompletedAt: row['last_completed_at'] == null
          ? null
          : DateTime.parse(row['last_completed_at'] as String),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HabitStat &&
        other.habitId == habitId &&
        other.completionCount == completionCount &&
        other.lastCompletedAt == lastCompletedAt;
  }

  @override
  int get hashCode => Object.hash(habitId, completionCount, lastCompletedAt);

  @override
  String toString() =>
      'HabitStat(habitId: $habitId, completionCount: $completionCount, '
      'lastCompletedAt: $lastCompletedAt)';
}
