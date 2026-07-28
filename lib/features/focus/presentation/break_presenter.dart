import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../habits/habits_controller.dart';
import '../focus_session.dart';
import '../focus_session_controller.dart';
import '../fullscreen_controller.dart';
import 'break_screen.dart';

/// Mounts above the router content and overlays [BreakScreen] whenever the
/// focus session enters a break phase.
///
/// Use this as the [MaterialApp.router] `builder` wrapper so the break surface
/// appears over ANY current screen with no Navigator-context dependency and no
/// push/pop race:
///
/// ```dart
/// builder: (context, child) => BreakPresenter(router: router, child: child!),
/// ```
///
/// The overlay is a [Stack] that covers the app when `phase.isBreak` and
/// disappears when the phase returns to focus -- driven by the controller
/// state, not any page's build method. [router] is passed down explicitly
/// (rather than looked up via `GoRouter.of(context)`) because the `builder`
/// context sits above the router's own inherited widget, so that lookup is
/// unreliable there; it is used to land the user back on [routeFocus] when a
/// break ends naturally, in case they navigated away while it was running.
class BreakPresenter extends ConsumerStatefulWidget {
  const BreakPresenter({required this.router, required this.child, super.key});

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<BreakPresenter> createState() => _BreakPresenterState();
}

class _BreakPresenterState extends ConsumerState<BreakPresenter> {
  /// Captured at break-entry so [BreakScreen] keeps a stable `isLongBreak`
  /// value even if the phase object changes during the break.
  bool _isLongBreak = false;

  @override
  void initState() {
    super.initState();
    // Capture initial phase in case we resume mid-break.
    final session = ref.read(focusSessionControllerProvider);
    if (session.phase.isBreak) {
      _isLongBreak = session.isLongBreak;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listen for phase transitions to drive fullscreen enter/exit.
    ref.listen<FocusPhase>(
      focusSessionControllerProvider.select((s) => s.phase),
      (previous, next) {
        final fullscreen = ref.read(fullscreenControllerProvider);
        if (next.isBreak && !(previous?.isBreak ?? false)) {
          // Entered a break phase.
          setState(() {
            _isLongBreak =
                ref.read(focusSessionControllerProvider).isLongBreak;
          });
          // Invalidate the habits list so the next BreakScreen build fetches
          // fresh eligibility flags (completed_today / completed_ever).
          // Invalidating on entry rather than mid-break prevents the current
          // break's cached presentation from flashing to the loading state.
          ref.invalidate(habitsListProvider);
          // Fire-and-forget per unawaited_futures convention (Future discarded
          // intentionally -- fullscreen toggling is best-effort).
          // ignore: discarded_futures
          fullscreen.enter();
        } else if (!(next.isBreak) && (previous?.isBreak ?? false)) {
          // Left a break phase.
          // ignore: discarded_futures
          fullscreen.exit();
          // Land the user back on the running timer -- but only when the
          // break ended naturally (advanced to the next focus phase), not
          // when Stop was pressed (next.phase == idle, which should not
          // yank the user anywhere). Guard on the current location so
          // repeated breaks cannot stack duplicate focus pages.
          if (next != FocusPhase.idle) {
            // `currentConfiguration.uri` only reflects declarative matches,
            // not imperative pushes, so it would stay stale after a `push`
            // (see RouteMatchList.uri docs). `routerDelegate.state` is built
            // from `currentConfiguration.last`, which does include the
            // pushed match, so it reflects the true current location.
            final location = widget.router.routerDelegate.state.matchedLocation;
            if (location != routeFocus) {
              _navigateToFocus();
            }
          }
        }
      },
    );

    final isBreak = ref.watch(
      focusSessionControllerProvider.select((s) => s.isBreak),
    );

    return Stack(
      children: [
        widget.child,
        if (isBreak)
          Positioned.fill(
            child: BreakScreen(isLongBreak: _isLongBreak),
          ),
      ],
    );
  }

  /// Pushes [routeFocus] onto the router so the running timer becomes
  /// visible again.
  ///
  /// Fire-and-forget: [GoRouter.push]'s returned future only resolves when
  /// the pushed route is later popped (like a dialog result), which does
  /// not apply here, so it is never awaited. Both synchronous and
  /// asynchronous failures are caught locally -- navigation is best-effort
  /// and must never propagate into the caller's state transition.
  void _navigateToFocus() {
    try {
      // ignore: discarded_futures
      widget.router.push<void>(routeFocus).catchError((Object error) {
        debugPrint('BreakPresenter: navigation to $routeFocus failed: $error');
      });
    } catch (error) {
      debugPrint('BreakPresenter: navigation to $routeFocus failed: $error');
    }
  }
}
