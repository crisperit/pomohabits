import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/preferences/preferences_providers.dart';
import '../../data/insights_repository.dart';
import 'focus_session.dart';

// ---------------------------------------------------------------------------
// Ticker seam -- injectable so unit tests drive transitions synchronously.
// ---------------------------------------------------------------------------

/// A handle returned by [TickerFactory] that allows the holder to cancel the
/// periodic tick subscription.
abstract class TickerHandle {
  void cancel();
}

/// Creates a periodic ticker that fires [onTick] once per second (or on the
/// test-controlled schedule) and returns a [TickerHandle] to cancel it.
typedef TickerFactory = TickerHandle Function(void Function() onTick);

/// Real production ticker: wraps [Timer.periodic] with a 1-second interval.
TickerHandle _realTicker(void Function() onTick) {
  final timer = Timer.periodic(const Duration(seconds: 1), (_) => onTick());
  return _TimerHandle(timer);
}

class _TimerHandle implements TickerHandle {
  _TimerHandle(this._timer);
  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}

/// Riverpod provider for the ticker factory. Override in tests with a
/// [FakeTickerFactory] to drive transitions without wall-clock delays.
final tickerFactoryProvider = Provider<TickerFactory>(
  (ref) => _realTicker,
);

// ---------------------------------------------------------------------------
// Clock seam -- injectable so tests can assert exact recorded timestamps.
// ---------------------------------------------------------------------------

/// Returns the current wall-clock time.
typedef Clock = DateTime Function();

/// Riverpod provider for the clock. Override in tests with a fixed or
/// controllable [Clock] to drive deterministic timestamps.
final clockProvider = Provider<Clock>((ref) => DateTime.now);

// ---------------------------------------------------------------------------
// Controller
// ---------------------------------------------------------------------------

class FocusSessionController extends Notifier<FocusSessionState> {
  TickerHandle? _ticker;

  @override
  FocusSessionState build() {
    ref.onDispose(_cancelTicker);
    return const FocusSessionState.initial();
  }

  /// Starts a new focus session from idle (or restarts from any phase).
  void start() {
    final config = ref.read(timerConfigProvider);
    final clock = ref.read(clockProvider);
    _cancelTicker();
    state = FocusSessionState(
      phase: FocusPhase.focus,
      remaining: config.workDuration,
      isRunning: true,
      completedFocusSessions: state.completedFocusSessions,
      startedAt: clock(),
    );
    _startTicker();
  }

  /// Pauses the running countdown without resetting remaining time.
  void pause() {
    if (!state.isRunning) return;
    _cancelTicker();
    state = state.copyWith(isRunning: false);
  }

  /// Resumes a paused countdown.
  void resume() {
    if (state.isRunning || state.phase == FocusPhase.idle) return;
    state = state.copyWith(isRunning: true);
    _startTicker();
  }

  /// Resets to idle and cancels any active timer.
  ///
  /// Records the outgoing phase as an ended-early session when it was a
  /// focus phase that had actually started -- stopping during a break, from
  /// idle, or twice in a row must record nothing. Reads the outgoing phase
  /// and its start before assigning [FocusSessionState.initial], since that
  /// assignment overwrites both.
  void reset() {
    _cancelTicker();
    final wasFocus = state.phase == FocusPhase.focus;
    final startedAt = state.startedAt;
    if (wasFocus && startedAt != null) {
      _recordFocusPhase(
        startedAt: startedAt,
        plannedSeconds: ref.read(timerConfigProvider).workDuration.inSeconds,
        completed: false,
      );
    }
    state = const FocusSessionState.initial();
  }

  /// Alias for [reset] -- matches the plan's stop() name.
  void stop() => reset();

  /// Immediately ends the current break and advances to the next focus session.
  ///
  /// This is the dismiss hatch that satisfies the "never trap the user behind
  /// an unkillable full-screen surface" guardrail (FR-007). If the session is
  /// not currently in a break phase, this is a no-op.
  void endBreak() {
    if (!state.phase.isBreak) return;
    _cancelTicker();
    _advancePhase();
    if (state.phase != FocusPhase.idle) _startTicker();
  }

  // -------------------------------------------------------------------------
  // Internal helpers
  // -------------------------------------------------------------------------

  void _startTicker() {
    final factory = ref.read(tickerFactoryProvider);
    _ticker = factory(_onTick);
  }

  void _cancelTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _onTick() {
    if (!state.isRunning) return;

    final newRemaining = state.remaining - const Duration(seconds: 1);

    if (newRemaining > Duration.zero) {
      state = state.copyWith(remaining: newRemaining);
      return;
    }

    // Remaining hit zero -- advance the phase.
    _cancelTicker();
    _advancePhase();
    if (state.phase != FocusPhase.idle) _startTicker();
  }

  void _advancePhase() {
    final config = ref.read(timerConfigProvider);
    switch (state.phase) {
      case FocusPhase.focus:
        // Capture the outgoing phase's start and planned duration into
        // locals first -- the state assignment below overwrites startedAt
        // with the break phase's own start, so recording after it would
        // record the wrong timestamp.
        final startedAt = state.startedAt;
        final plannedSeconds = config.workDuration.inSeconds;
        final completed = state.completedFocusSessions + 1;
        final nextPhase = completed % config.sessionsUntilLongBreak == 0
            ? FocusPhase.longBreak
            : FocusPhase.shortBreak;
        final breakDuration = nextPhase == FocusPhase.longBreak
            ? config.longBreakDuration
            : config.shortBreakDuration;
        if (startedAt != null) {
          _recordFocusPhase(
            startedAt: startedAt,
            plannedSeconds: plannedSeconds,
            completed: true,
          );
        }
        state = FocusSessionState(
          phase: nextPhase,
          remaining: breakDuration,
          isRunning: true,
          completedFocusSessions: completed,
        );

      case FocusPhase.shortBreak:
      case FocusPhase.longBreak:
        state = FocusSessionState(
          phase: FocusPhase.focus,
          remaining: config.workDuration,
          isRunning: true,
          completedFocusSessions: state.completedFocusSessions,
          startedAt: ref.read(clockProvider)(),
        );

      case FocusPhase.idle:
        // Should not happen; do nothing.
        break;
    }
  }

  /// Fire-and-forget recorder for one ended focus phase.
  ///
  /// Invoked without `await` from its call sites: the NFR is that recording
  /// must never delay or break a break transition, so every error -- sync or
  /// async, including from the provider reads themselves -- is swallowed to
  /// a [debugPrint] and never propagates into the state machine.
  ///
  /// ponytail: `elapsed` (ended_at - started_at) is wall-clock, so a paused
  /// session counts its paused time as elapsed too. Upgrade path: accumulate
  /// true active time in [FocusSessionState] if history ever needs to be
  /// trustworthy to the minute.
  void _recordFocusPhase({
    required DateTime startedAt,
    required int plannedSeconds,
    required bool completed,
  }) {
    try {
      final repository = ref.read(insightsRepositoryProvider);
      final label = ref.read(focusTaskLabelProvider);
      final clock = ref.read(clockProvider);
      unawaited(
        repository
            .recordFocusSession(
              startedAt: startedAt,
              endedAt: clock(),
              plannedSeconds: plannedSeconds,
              completed: completed,
              label: label.isEmpty ? null : label,
            )
            .catchError((Object error) {
          debugPrint('recordFocusSession failed: $error');
        }),
      );
    } catch (error) {
      debugPrint('recordFocusSession failed: $error');
    }
  }
}

final focusSessionControllerProvider =
    NotifierProvider<FocusSessionController, FocusSessionState>(
  FocusSessionController.new,
);
