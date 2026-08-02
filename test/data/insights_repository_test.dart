import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pomohabits/core/supabase/auth_providers.dart';
import 'package:pomohabits/data/focus_session_record.dart';
import 'package:pomohabits/data/habit_stat.dart';
import 'package:pomohabits/data/insights_repository.dart';

import '../helpers/stub_filter_builder.dart';

void main() {
  group('FocusSessionRecord.fromRow', () {
    final baseRow = <String, dynamic>{
      'id': 'session-1',
      'started_at': '2026-01-01T10:00:00.000Z',
      'ended_at': '2026-01-01T10:25:00.000Z',
      'planned_seconds': 1500,
      'completed': true,
    };

    test('maps all fields correctly', () {
      final record = FocusSessionRecord.fromRow({
        ...baseRow,
        'focus_task_label': 'Write report',
      });

      expect(record.id, 'session-1');
      expect(record.startedAt, DateTime.parse('2026-01-01T10:00:00.000Z'));
      expect(record.endedAt, DateTime.parse('2026-01-01T10:25:00.000Z'));
      expect(record.plannedSeconds, 1500);
      expect(record.completed, isTrue);
      expect(record.focusTaskLabel, 'Write report');
    });

    test('focus_task_label is null when key is absent', () {
      final record = FocusSessionRecord.fromRow(baseRow);
      expect(record.focusTaskLabel, isNull);
    });

    test('focus_task_label is null when key is present and null', () {
      final record =
          FocusSessionRecord.fromRow({...baseRow, 'focus_task_label': null});
      expect(record.focusTaskLabel, isNull);
    });

    test('elapsed is the wall-clock difference between started and ended',
        () {
      final record = FocusSessionRecord.fromRow(baseRow);
      expect(record.elapsed, const Duration(minutes: 25));
    });
  });

  group('HabitStat.fromRow', () {
    test('maps all fields correctly', () {
      final stat = HabitStat.fromRow({
        'habit_id': 'habit-1',
        'completion_count': 3,
        'last_completed_at': '2026-01-05T08:00:00.000Z',
      });

      expect(stat.habitId, 'habit-1');
      expect(stat.completionCount, 3);
      expect(stat.lastCompletedAt, DateTime.parse('2026-01-05T08:00:00.000Z'));
    });

    test('last_completed_at is null for a never-completed habit', () {
      final stat = HabitStat.fromRow({
        'habit_id': 'habit-2',
        'completion_count': 0,
        'last_completed_at': null,
      });

      expect(stat.completionCount, 0);
      expect(stat.lastCompletedAt, isNull);
    });

    test('completion_count parses when serialized as a bigint string', () {
      final stat = HabitStat.fromRow({
        'habit_id': 'habit-3',
        'completion_count': '42',
        'last_completed_at': null,
      });

      expect(stat.completionCount, 42);
    });
  });

  group('InsightsRepository', () {
    test(
        'recordFocusSession calls rpc with p_-prefixed keys and UTC ISO-8601 timestamps',
        () async {
      final stub = _StubClient(rpcResult: 'new-id');
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      final startedAt = DateTime.utc(2026, 1, 1, 10);
      final endedAt = DateTime.utc(2026, 1, 1, 10, 25);

      await container.read(insightsRepositoryProvider).recordFocusSession(
            startedAt: startedAt,
            endedAt: endedAt,
            plannedSeconds: 1500,
            completed: true,
            label: 'Write report',
          );

      expect(stub.lastRpcFn, 'record_focus_session');
      expect(stub.lastRpcParams, {
        'p_started_at': startedAt.toIso8601String(),
        'p_ended_at': endedAt.toIso8601String(),
        'p_planned_seconds': 1500,
        'p_completed': true,
        'p_focus_task_label': 'Write report',
      });
    });

    test('recordFocusSession converts local timestamps to UTC before sending',
        () async {
      final stub = _StubClient(rpcResult: 'new-id');
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      // Local (non-UTC) DateTimes, deliberately not pre-converted by the
      // caller, to prove the repository itself performs the UTC conversion.
      final startedAt = DateTime(2026, 1, 1, 10);
      final endedAt = DateTime(2026, 1, 1, 10, 25);

      await container.read(insightsRepositoryProvider).recordFocusSession(
            startedAt: startedAt,
            endedAt: endedAt,
            plannedSeconds: 1500,
            completed: false,
          );

      expect(
        stub.lastRpcParams!['p_started_at'],
        startedAt.toUtc().toIso8601String(),
      );
      expect(
        stub.lastRpcParams!['p_ended_at'],
        endedAt.toUtc().toIso8601String(),
      );
      expect(stub.lastRpcParams!['p_focus_task_label'], isNull);
    });

    test('recordFocusSession propagates PostgrestException without swallowing',
        () async {
      final stub = _StubClient(
        rpcError: const PostgrestException(message: 'db error'),
      );
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(insightsRepositoryProvider).recordFocusSession(
              startedAt: DateTime.utc(2026, 1, 1),
              endedAt: DateTime.utc(2026, 1, 1, 0, 25),
              plannedSeconds: 1500,
              completed: true,
            ),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('fetchSessions forwards limit as p_limit and maps rows', () async {
      final stub = _StubClient(
        rpcResult: [
          {
            'id': 'session-1',
            'started_at': '2026-01-01T10:00:00.000Z',
            'ended_at': '2026-01-01T10:25:00.000Z',
            'planned_seconds': 1500,
            'completed': true,
            'focus_task_label': 'Write report',
          },
          {
            'id': 'session-2',
            'started_at': '2026-01-02T10:00:00.000Z',
            'ended_at': '2026-01-02T10:10:00.000Z',
            'planned_seconds': 1500,
            'completed': false,
            'focus_task_label': null,
          },
        ],
      );
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      final sessions = await container
          .read(insightsRepositoryProvider)
          .fetchSessions(limit: 50);

      expect(stub.lastRpcFn, 'list_focus_sessions');
      expect(stub.lastRpcParams, {'p_limit': 50});
      expect(sessions.length, 2);
      expect(sessions[0].id, 'session-1');
      expect(sessions[0].focusTaskLabel, 'Write report');
      expect(sessions[1].id, 'session-2');
      expect(sessions[1].focusTaskLabel, isNull);
    });

    test('fetchSessions defaults limit to 100', () async {
      final stub = _StubClient(rpcResult: <dynamic>[]);
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      await container.read(insightsRepositoryProvider).fetchSessions();

      expect(stub.lastRpcParams, {'p_limit': 100});
    });

    test('fetchSessions throws StateError on a non-List response', () async {
      final stub = _StubClient(rpcResult: {'not': 'a list'});
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(insightsRepositoryProvider).fetchSessions(),
        throwsA(isA<StateError>()),
      );
    });

    test('fetchSessions propagates PostgrestException without swallowing',
        () async {
      final stub = _StubClient(
        rpcError: const PostgrestException(message: 'db error'),
      );
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(insightsRepositoryProvider).fetchSessions(),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('fetchHabitStats calls habit_stats rpc and maps rows', () async {
      final stub = _StubClient(
        rpcResult: [
          {
            'habit_id': 'habit-1',
            'completion_count': 2,
            'last_completed_at': '2026-01-05T08:00:00.000Z',
          },
          {
            'habit_id': 'habit-2',
            'completion_count': 0,
            'last_completed_at': null,
          },
        ],
      );
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      final stats =
          await container.read(insightsRepositoryProvider).fetchHabitStats();

      expect(stub.lastRpcFn, 'habit_stats');
      expect(stats.length, 2);
      expect(stats[0].habitId, 'habit-1');
      expect(stats[0].completionCount, 2);
      expect(stats[1].habitId, 'habit-2');
      expect(stats[1].completionCount, 0);
      expect(stats[1].lastCompletedAt, isNull);
    });

    test('fetchHabitStats throws StateError on a non-List response', () async {
      final stub = _StubClient(rpcResult: {'not': 'a list'});
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(insightsRepositoryProvider).fetchHabitStats(),
        throwsA(isA<StateError>()),
      );
    });

    test('fetchHabitStats propagates PostgrestException without swallowing',
        () async {
      final stub = _StubClient(
        rpcError: const PostgrestException(message: 'db error'),
      );
      final container = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWith((ref) => stub)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(insightsRepositoryProvider).fetchHabitStats(),
        throwsA(isA<PostgrestException>()),
      );
    });
  });
}

// ---------------------------------------------------------------------------
// Hand-rolled stub - no mocking library, mirrors habits_repository_test.dart
// ---------------------------------------------------------------------------

class _StubClient implements SupabaseClient {
  _StubClient({this.rpcResult, this.rpcError});

  final dynamic rpcResult;
  final PostgrestException? rpcError;

  String? lastRpcFn;
  Map<String, dynamic>? lastRpcParams;

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    get = false,
  }) {
    lastRpcFn = fn;
    lastRpcParams = params;
    if (rpcError != null) {
      return StubFilterBuilder<T>(Future<T>.error(rpcError!));
    }
    return StubFilterBuilder<T>(Future<T>.value(rpcResult as T));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
