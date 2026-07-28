import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase/auth_providers.dart';
import 'focus_session_record.dart';
import 'habit_stat.dart';

const _rpcRecordFocusSession = 'record_focus_session';
const _rpcListFocusSessions = 'list_focus_sessions';
const _rpcHabitStats = 'habit_stats';

class InsightsRepository {
  InsightsRepository(this._client);

  final SupabaseClient _client;

  Future<void> recordFocusSession({
    required DateTime startedAt,
    required DateTime endedAt,
    required int plannedSeconds,
    required bool completed,
    String? label,
  }) async {
    try {
      await _client.rpc(
        _rpcRecordFocusSession,
        params: {
          'p_started_at': startedAt.toUtc().toIso8601String(),
          'p_ended_at': endedAt.toUtc().toIso8601String(),
          'p_planned_seconds': plannedSeconds,
          'p_completed': completed,
          'p_focus_task_label': label,
        },
      );
    } on PostgrestException catch (e) {
      debugPrint('recordFocusSession failed: $e');
      rethrow;
    }
  }

  Future<List<FocusSessionRecord>> fetchSessions({int limit = 100}) async {
    try {
      final data = await _client.rpc(
        _rpcListFocusSessions,
        params: {'p_limit': limit},
      );
      if (data is! List) {
        throw StateError(
          'list_focus_sessions returned an unexpected response shape: '
          '${data.runtimeType}',
        );
      }
      return data
          .map((r) => FocusSessionRecord.fromRow(r as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      debugPrint('fetchSessions failed: $e');
      rethrow;
    }
  }

  Future<List<HabitStat>> fetchHabitStats() async {
    try {
      final data = await _client.rpc(_rpcHabitStats);
      if (data is! List) {
        throw StateError(
          'habit_stats returned an unexpected response shape: '
          '${data.runtimeType}',
        );
      }
      return data
          .map((r) => HabitStat.fromRow(r as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      debugPrint('fetchHabitStats failed: $e');
      rethrow;
    }
  }
}

final insightsRepositoryProvider = Provider<InsightsRepository>(
  (ref) => InsightsRepository(ref.watch(supabaseClientProvider)),
);
