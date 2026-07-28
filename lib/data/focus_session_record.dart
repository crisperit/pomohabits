/// Immutable model for one recorded focus session, as returned by
/// `list_focus_sessions`.
class FocusSessionRecord {
  const FocusSessionRecord({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.plannedSeconds,
    required this.completed,
    this.focusTaskLabel,
  });

  final String id;

  /// UTC wall-clock start of the session. Converted to local time by the
  /// surface for display, not here.
  final DateTime startedAt;

  /// UTC wall-clock end of the session.
  final DateTime endedAt;

  final int plannedSeconds;
  final bool completed;
  final String? focusTaskLabel;

  /// Wall-clock duration of the session.
  Duration get elapsed => endedAt.difference(startedAt);

  factory FocusSessionRecord.fromRow(Map<String, dynamic> row) {
    return FocusSessionRecord(
      id: row['id'] as String,
      startedAt: DateTime.parse(row['started_at'] as String),
      endedAt: DateTime.parse(row['ended_at'] as String),
      plannedSeconds: row['planned_seconds'] as int,
      completed: row['completed'] as bool,
      focusTaskLabel: row['focus_task_label'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FocusSessionRecord &&
        other.id == id &&
        other.startedAt == startedAt &&
        other.endedAt == endedAt &&
        other.plannedSeconds == plannedSeconds &&
        other.completed == completed &&
        other.focusTaskLabel == focusTaskLabel;
  }

  @override
  int get hashCode => Object.hash(
        id,
        startedAt,
        endedAt,
        plannedSeconds,
        completed,
        focusTaskLabel,
      );

  @override
  String toString() =>
      'FocusSessionRecord(id: $id, startedAt: $startedAt, endedAt: $endedAt, '
      'plannedSeconds: $plannedSeconds, completed: $completed, '
      'focusTaskLabel: $focusTaskLabel)';
}
