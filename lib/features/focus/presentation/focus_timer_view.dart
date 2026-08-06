import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/preferences/preferences_providers.dart';
import '../../../l10n/app_localizations.dart';
import '../focus_session.dart';
import '../focus_session_controller.dart';
import '../timer_config.dart';
import 'focus_task_field.dart';

/// The running/paused/break body of the focus timer: phase label, progress
/// ring with the countdown inside it, the task field, and phase-appropriate
/// controls (Pause/Resume/Stop).
///
/// Extracted from the former standalone FocusPage screen so [HomePage] can
/// show it inline once a session is in progress instead of navigating to a
/// separate route -- starting a session no longer pushes anywhere; Home's
/// body just switches from the idle layout to this one.
class FocusTimerView extends ConsumerWidget {
  const FocusTimerView({super.key});

  static const _ringSize = 260.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(focusSessionControllerProvider);
    final config = ref.watch(timerConfigProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _phaseLabel(l10n, session, config),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: _ringSize,
              height: _ringSize,
              child: CircularProgressIndicator(
                value: _elapsedFraction(session, config),
                strokeWidth: 6,
                strokeCap: StrokeCap.round,
                backgroundColor: colorScheme.surfaceContainerHighest,
                color: session.phase.isBreak
                    ? colorScheme.tertiary
                    : colorScheme.primary,
              ),
            ),
            Text(
              _countdownText(session, config.workDuration),
              style: Theme.of(context).textTheme.displayLarge,
            ),
          ],
        ),
        const SizedBox(height: 24),
        const FocusTaskField(),
        const SizedBox(height: 24),
        _buildControls(context, l10n, ref, session),
      ],
    );
  }

  /// Returns the formatted countdown string.
  ///
  /// While idle, shows [idlePreview] (the configured work duration) instead of
  /// `00:00` so the user knows how long the session will be. [FocusTimerView]
  /// is only shown once a session is in progress, so this branch is
  /// defensive rather than reachable in practice.
  String _countdownText(FocusSessionState session, Duration idlePreview) {
    if (session.phase == FocusPhase.idle) {
      return formatRemaining(idlePreview);
    }
    return formatRemaining(session.remaining);
  }

  /// Phase label shown above the progress ring.
  ///
  /// The focus phase shows cycle position ("Session N of M") instead of the
  /// l10n `focusPhaseFocus` string ("Focus"), which merely duplicated the
  /// AppBar title and route name. Idle and break phases keep their l10n
  /// labels since those convey state the AppBar title does not.
  ///
  /// N wraps within the configured cycle: [FocusSessionState.completedFocusSessions]
  /// counts monotonically across cycles, so `% sessionsUntilLongBreak` resets
  /// it back to 1 after each long break.
  String _phaseLabel(
    AppLocalizations l10n,
    FocusSessionState session,
    TimerConfig config,
  ) => switch (session.phase) {
    FocusPhase.idle => l10n.focusReady,
    FocusPhase.focus => l10n.focusSessionCounter(
        session.completedFocusSessions % config.sessionsUntilLongBreak + 1,
        config.sessionsUntilLongBreak,
      ),
    FocusPhase.shortBreak => l10n.focusPhaseShortBreak,
    FocusPhase.longBreak => l10n.focusPhaseLongBreak,
  };

  /// Fraction of the current phase's duration that has elapsed, for the
  /// progress ring's [CircularProgressIndicator.value].
  ///
  /// Idle has no active phase-duration to track, so this returns `0` rather
  /// than `null` -- a `null` value would make the indicator spin
  /// indeterminately instead of resting on an empty track.
  double _elapsedFraction(FocusSessionState session, TimerConfig config) {
    final total = switch (session.phase) {
      FocusPhase.idle => null,
      FocusPhase.focus => config.workDuration,
      FocusPhase.shortBreak => config.shortBreakDuration,
      FocusPhase.longBreak => config.longBreakDuration,
    };
    if (total == null || total == Duration.zero) return 0;
    final elapsed = total - session.remaining;
    return (elapsed.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
  }

  Widget _buildControls(
    BuildContext context,
    AppLocalizations l10n,
    WidgetRef ref,
    FocusSessionState session,
  ) {
    final notifier = ref.read(focusSessionControllerProvider.notifier);

    if (session.phase == FocusPhase.idle) {
      return FilledButton(
        onPressed: notifier.start,
        child: Text(l10n.focusStart),
      );
    }

    if (session.isRunning) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FilledButton(onPressed: notifier.pause, child: Text(l10n.focusPause)),
          const SizedBox(width: 16),
          OutlinedButton(onPressed: notifier.stop, child: Text(l10n.focusStop)),
        ],
      );
    }

    // Paused: phase != idle && !isRunning
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FilledButton(onPressed: notifier.resume, child: Text(l10n.focusResume)),
        const SizedBox(width: 16),
        OutlinedButton(onPressed: notifier.stop, child: Text(l10n.focusStop)),
      ],
    );
  }
}
