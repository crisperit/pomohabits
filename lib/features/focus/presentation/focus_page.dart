import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/preferences/preferences_providers.dart';
import '../../../l10n/app_localizations.dart';
import '../focus_session.dart';
import '../focus_session_controller.dart';

class FocusPage extends ConsumerWidget {
  const FocusPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(focusSessionControllerProvider);
    final idlePreview = ref.watch(timerConfigProvider).workDuration;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.focusTitle),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _phaseLabel(l10n, session.phase),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Text(
              _countdownText(session, idlePreview),
              style: Theme.of(context).textTheme.displayLarge,
            ),
            const SizedBox(height: 32),
            const _FocusTaskField(),
            const SizedBox(height: 32),
            _buildControls(context, l10n, ref, session),
          ],
        ),
      ),
    );
  }

  /// Returns the formatted countdown string.
  ///
  /// While idle, shows [idlePreview] (the configured work duration) instead of
  /// `00:00` so the user knows how long the session will be.
  String _countdownText(FocusSessionState session, Duration idlePreview) {
    if (session.phase == FocusPhase.idle) {
      return formatRemaining(idlePreview);
    }
    return formatRemaining(session.remaining);
  }

  String _phaseLabel(AppLocalizations l10n, FocusPhase phase) =>
      switch (phase) {
        FocusPhase.idle => l10n.focusReady,
        FocusPhase.focus => l10n.focusPhaseFocus,
        FocusPhase.shortBreak => l10n.focusPhaseShortBreak,
        FocusPhase.longBreak => l10n.focusPhaseLongBreak,
      };

  Widget _buildControls(
    BuildContext context,
    AppLocalizations l10n,
    WidgetRef ref,
    FocusSessionState session,
  ) {
    final notifier = ref.read(focusSessionControllerProvider.notifier);

    if (session.phase == FocusPhase.idle) {
      return ElevatedButton(
        onPressed: notifier.start,
        child: Text(l10n.focusStart),
      );
    }

    if (session.isRunning) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ElevatedButton(
            onPressed: notifier.pause,
            child: Text(l10n.focusPause),
          ),
          const SizedBox(width: 16),
          OutlinedButton(
            onPressed: notifier.stop,
            child: Text(l10n.focusStop),
          ),
        ],
      );
    }

    // Paused: phase != idle && !isRunning
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ElevatedButton(
          onPressed: notifier.resume,
          child: Text(l10n.focusResume),
        ),
        const SizedBox(width: 16),
        OutlinedButton(
          onPressed: notifier.stop,
          child: Text(l10n.focusStop),
        ),
      ],
    );
  }
}

/// Editable single-line field for the per-session focus-task label.
///
/// Seeds its [TextEditingController] from [focusTaskLabelProvider] once in
/// [initState] and never writes provider state back into the controller:
/// echoing the trimmed provider value back would eat a space the moment the
/// user types one and would fight the cursor position. Every keystroke pushes
/// straight to [FocusTaskLabelNotifier.set] via [_persist], which persists
/// immediately and surfaces a write failure with a resync and a SnackBar.
class _FocusTaskField extends ConsumerStatefulWidget {
  const _FocusTaskField();

  @override
  ConsumerState<_FocusTaskField> createState() => _FocusTaskFieldState();
}

class _FocusTaskFieldState extends ConsumerState<_FocusTaskField> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(focusTaskLabelProvider);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Persists [value] via [FocusTaskLabelNotifier.set], awaited so a write
  /// failure can be surfaced instead of becoming an unhandled async error.
  ///
  /// On failure, guards on [mounted] first, before touching [_controller] or
  /// [context]. This differs from the order in `break_screen.dart`'s
  /// `_markComplete`, which reverts local state before its [mounted] guard
  /// because that revert is still safe after disposal: here the revert
  /// mutates a [TextEditingController] that may already be disposed, so the
  /// guard must come first. Once [mounted] is confirmed, resyncs the
  /// controller text to the (reverted) provider value and shows a SnackBar.
  Future<void> _persist(String value) async {
    try {
      await ref.read(focusTaskLabelProvider.notifier).set(value);
    } catch (_) {
      if (!mounted) return;
      final reverted = ref.read(focusTaskLabelProvider);
      setState(() {
        _controller.value = TextEditingValue(
          text: reverted,
          selection: TextSelection.collapsed(offset: reverted.length),
        );
      });
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.focusTaskSaveError)),
      );
    }
  }

  void _onChanged(String value) {
    unawaited(_persist(value));
    setState(() {});
  }

  void _clear() {
    _controller.clear();
    unawaited(_persist(''));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: TextField(
        key: const ValueKey('focusTaskField'),
        controller: _controller,
        decoration: InputDecoration(
          labelText: l10n.focusTaskLabelHint,
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: l10n.focusTaskClearTooltip,
                  onPressed: _clear,
                ),
        ),
        inputFormatters: [
          LengthLimitingTextInputFormatter(FocusTaskLabelNotifier.maxLength),
        ],
        onChanged: _onChanged,
      ),
    );
  }
}
