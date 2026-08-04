import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../habits/habits_controller.dart';
import '../focus_session.dart';
import '../focus_session_controller.dart';
import '../fullscreen_controller.dart';
import 'break_screen.dart';

/// Fade duration for the break overlay's entrance/exit.
///
/// No shared motion-duration token exists in lib/core/theme/ yet (checked:
/// app_theme.dart only holds colour/shape tokens) -- matches the ~300ms pace
/// BreakScreen's own content entrance already uses (see
/// BreakScreen._entrance) rather than introducing a token system for one
/// transition.
const _breakFadeDuration = Duration(milliseconds: 250);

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
/// unreliable there; it is used to land the user back on [routeHome] --
/// which now owns the running timer -- when a break ends naturally, in case
/// they navigated away while it was running.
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
          // Land the user back on Home -- the single screen that now owns
          // the running timer -- but only when the break ended naturally
          // (advanced to the next focus phase), not when Stop was pressed
          // (next.phase == idle, which should not yank the user anywhere).
          // Guard on the current location so repeated breaks cannot
          // re-trigger navigation once already on Home.
          if (next != FocusPhase.idle) {
            // `currentConfiguration.uri` only reflects declarative matches,
            // not imperative pushes, so it would stay stale after a `push`
            // (see RouteMatchList.uri docs). `routerDelegate.state` is built
            // from `currentConfiguration.last`, which does include the
            // pushed match, so it reflects the true current location.
            final location = widget.router.routerDelegate.state.matchedLocation;
            if (location != routeHome) {
              _returnToHome();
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
        Positioned.fill(
          // BreakScreen mounts above the router's Navigator (see class doc),
          // so it has no Overlay ancestor of its own -- and Overlay ancestry
          // is what Tooltip (used by the mark-complete IconButtons) needs to
          // find a place to paint. Giving it its own Overlay here supplies
          // that without depending on the Navigator underneath.
          //
          // ScaffoldMessenger (used by BreakScreen's error SnackBar) and
          // PopScope both resolve independently of Overlay ancestry --
          // ScaffoldMessenger is provided above this whole builder subtree
          // by MaterialApp itself, and PopScope looks up a ModalRoute
          // (which BreakScreen has never had, break-screen or not) -- so
          // neither is affected by adding this Overlay.
          //
          // AnimatedSwitcher (not a raw `if (isBreak)`) so leaving a break
          // fades the overlay out over _breakFadeDuration instead of
          // vanishing the same frame -- it keeps the outgoing Overlay
          // mounted for the reverse transition, then drops it entirely once
          // settled. The default transitionBuilder (FadeTransition) covers
          // both directions with one animation.
          //
          // Both children need distinct explicit Keys: AnimatedSwitcher's
          // default transitionBuilder keys each entry's FadeTransition off
          // the child's own key (null for both here otherwise), and its
          // build() filters any outgoing entry whose computed key matches
          // the current entry's -- with matching (null-derived) keys the
          // outgoing Overlay was silently dropped from the tree on the same
          // frame instead of animating out. Confirmed via an isolated
          // AnimatedSwitcher(Overlay <-> SizedBox.shrink) repro outside this
          // app's code before landing this fix.
          //
          // IgnorePointer wraps the whole switcher (not each branch inside
          // it) because `ignoring` must flip the instant `isBreak` flips --
          // this outer build() reruns immediately on that state change, but
          // the outgoing branch's own widget instance does not: once
          // `isBreak` goes false the ternary below stops producing the
          // Overlay branch at all, so AnimatedSwitcher just keeps rendering
          // the exact widget object it was handed on the last build where
          // isBreak was still true -- an IgnorePointer nested inside that
          // branch would have its `ignoring` frozen at the value computed
          // back then (false) for the entire fade-out. Wrapping the
          // switcher itself ties `ignoring` to the current `isBreak` on
          // every rebuild instead, independent of the animation.
          child: IgnorePointer(
            ignoring: !isBreak,
            child: AnimatedSwitcher(
              duration: _breakFadeDuration,
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: isBreak
                  ? Overlay(
                      key: const ValueKey('break-overlay'),
                      initialEntries: [
                        OverlayEntry(
                          builder: (context) =>
                              BreakScreen(isLongBreak: _isLongBreak),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(key: ValueKey('no-break')),
            ),
          ),
        ),
      ],
    );
  }

  /// Returns to [routeHome] so the running timer -- which now lives on Home
  /// itself rather than a separate pushed route -- becomes visible again.
  ///
  /// Uses [GoRouter.go], not [GoRouter.push]: Home is the single screen the
  /// timer lives on, not one destination among several the session could be
  /// pushed onto, so any routes pushed on top (Habits, Insights, ...) while
  /// the break ran should be cleared rather than stacked further -- exactly
  /// what replacing the match list with [routeHome] does. Errors are still
  /// caught locally rather than propagated -- navigation here is
  /// best-effort and must never propagate into the caller's state
  /// transition.
  void _returnToHome() {
    try {
      widget.router.go(routeHome);
    } catch (error) {
      debugPrint('BreakPresenter: navigation to $routeHome failed: $error');
    }
  }
}
