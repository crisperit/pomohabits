import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/preferences/preferences_providers.dart';
import '../../../core/supabase/auth_providers.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/auth_controller.dart';
import '../../focus/focus_session.dart';
import '../../focus/focus_session_controller.dart';
import '../../focus/presentation/focus_task_field.dart';
import '../../focus/presentation/focus_timer_view.dart';
import '../../settings/presentation/settings_dialog.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  /// Owns keyboard focus so the Space shortcut below is reachable as soon as
  /// Home mounts, mirroring the [FocusNode] + `requestFocus` idiom
  /// `break_screen.dart` uses for its own Escape shortcut.
  final FocusNode _focusNode = FocusNode(debugLabel: 'HomePage');

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  /// Space starts from idle, pauses while running, resumes while paused.
  ///
  /// Inert during a break: `BreakPresenter` overlays `BreakScreen` above Home
  /// then, and a Space press must not reach through the overlay to toggle
  /// the timer underneath. Also inert while the focus task field (or any
  /// other text-editing widget) holds primary focus -- `CallbackShortcuts`
  /// only stops receiving a key once a focused descendant's own key handling
  /// claims it, and plain character keys like Space are inserted via the
  /// platform text-input channel rather than that key-handling path, so
  /// without this guard the field would both type the space and toggle the
  /// timer at once.
  void _handleSpace(FocusSessionState session) {
    if (session.phase.isBreak) return;
    final focusedContext = FocusManager.instance.primaryFocus?.context;
    if (focusedContext?.findAncestorWidgetOfExactType<EditableText>() !=
        null) {
      return;
    }
    final notifier = ref.read(focusSessionControllerProvider.notifier);
    if (session.phase == FocusPhase.idle) {
      notifier.start();
    } else if (session.isRunning) {
      notifier.pause();
    } else {
      notifier.resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(currentSessionProvider);
    final fullName = session?.user.userMetadata?['full_name'] as String?;
    final heroName = _heroName(fullName, session?.user.email);
    final workDuration = ref.watch(timerConfigProvider).workDuration;
    // Watched (not read) so the countdown token below updates live once a
    // session is already running -- a static, configured-duration preview
    // next to an in-progress session would be a lie about how much time is
    // actually left.
    final focusSession = ref.watch(focusSessionControllerProvider);
    final sessionInProgress = focusSession.phase != FocusPhase.idle;

    // Show a SnackBar when signOut lands in an error state so the user knows
    // the action failed (session was not cleared).
    ref.listen<AsyncValue<void>>(authControllerProvider, (prev, next) {
      if (next.hasError && !(prev?.hasError ?? false)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.authErrorUnexpected)));
      }
    });

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () =>
            _handleSpace(focusSession),
      },
      child: Focus(
        focusNode: _focusNode,
        child: Scaffold(
          appBar: AppBar(
            title: Text(l10n.appTitle),
            actions: [
              IconButton(
                icon: const Icon(Icons.checklist),
                tooltip: l10n.homeHabitsTooltip,
                onPressed: () => unawaited(context.push(routeHabits)),
              ),
              IconButton(
                icon: const Icon(Icons.insights),
                tooltip: l10n.homeInsightsTooltip,
                onPressed: () => unawaited(context.push(routeInsights)),
              ),
              PopupMenuButton<_HomeMenuAction>(
                onSelected: (action) {
                  switch (action) {
                    case _HomeMenuAction.settings:
                      showDialog<void>(
                        context: context,
                        builder: (_) => const SettingsDialog(),
                      );
                    case _HomeMenuAction.signOut:
                      // signOut is fire-and-forget: the router redirect (F-01)
                      // returns the user to /sign-in once the session clears
                      // via the auth stream.
                      ref.read(authControllerProvider.notifier).signOut();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _HomeMenuAction.settings,
                    child: Text(l10n.settingsTitle),
                  ),
                  PopupMenuItem(
                    value: _HomeMenuAction.signOut,
                    child: Text(l10n.authSignOut),
                  ),
                ],
              ),
            ],
          ),
          // Upper-third position + a maxWidth so the hero doesn't float
          // centered in a void on desktop widths (P2).
          body: Align(
            alignment: const Alignment(0, -1 / 3),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              // SingleChildScrollView (not a bare Column) so FocusTimerView's
              // 260px progress ring never forces a RenderFlex overflow on
              // short mobile viewports -- mirrors the former FocusPage's own
              // scroll wrapper, now that its content lives here.
              child: SingleChildScrollView(
                child: sessionInProgress
                    ? const FocusTimerView()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.homeGreeting(heroName),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          // Idle preview of the configured work duration --
                          // once a session starts, this whole branch is
                          // replaced by FocusTimerView, which shows the live
                          // remaining time instead so it never lies about
                          // progress already made elsewhere.
                          Text(
                            formatRemaining(workDuration),
                            style: Theme.of(context).textTheme.displayLarge,
                          ),
                          const SizedBox(height: 24),
                          const FocusTaskField(),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            onPressed: () => ref
                                .read(focusSessionControllerProvider.notifier)
                                .start(),
                            icon: const Icon(Icons.play_arrow),
                            label: Text(l10n.focusStart),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// First name from [fullName], or the local-part of [email] when no full
/// name is set. Drops the raw email as the greeting subject (quick win 8) --
/// an email address is not a name.
String _heroName(String? fullName, String? email) {
  final trimmedName = fullName?.trim();
  if (trimmedName != null && trimmedName.isNotEmpty) {
    return trimmedName.split(RegExp(r'\s+')).first;
  }
  if (email == null) return '';
  final at = email.indexOf('@');
  return at > 0 ? email.substring(0, at) : email;
}

enum _HomeMenuAction { settings, signOut }
