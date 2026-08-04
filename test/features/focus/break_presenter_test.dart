import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pomohabits/app/app.dart';
import 'package:pomohabits/app/router.dart';
import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/core/supabase/auth_providers.dart';
import 'package:pomohabits/data/habit.dart';
import 'package:pomohabits/features/focus/focus_session.dart';
import 'package:pomohabits/features/focus/focus_session_controller.dart';
import 'package:pomohabits/features/focus/fullscreen_controller.dart';
import 'package:pomohabits/features/focus/presentation/break_screen.dart';
import 'package:pomohabits/features/habits/habits_controller.dart';
import 'package:pomohabits/features/habits/presentation/habits_page.dart';
import 'package:pomohabits/features/home/presentation/home_page.dart';

// ---------------------------------------------------------------------------
// Fake focus controller -- exposes `emit` so tests can drive phase
// transitions directly (mirrors _FakeFocusController in break_screen_test.dart
// / focus_page_test.dart, plus a test hook to trigger ref.listen callbacks
// without wiring a real ticker).
// ---------------------------------------------------------------------------

class _FakeFocusController extends FocusSessionController {
  _FakeFocusController(this._initial);

  final FocusSessionState _initial;

  /// Records [endBreak] calls -- e.g. so a test can confirm the Escape
  /// shortcut reached BreakScreen's binding in the real router topology.
  int endBreakCalls = 0;

  /// Records [pause] calls -- e.g. so a test can confirm Home's Space
  /// shortcut reached the controller in the real router topology.
  int pauseCalls = 0;

  @override
  FocusSessionState build() => _initial;

  /// Directly assigns [state], firing BreakPresenter's `ref.listen` callback
  /// exactly as a real phase transition would.
  void emit(FocusSessionState next) => state = next;

  @override
  void start() {}

  @override
  void pause() => pauseCalls++;

  @override
  void resume() {}

  @override
  void stop() {}

  @override
  void reset() {}

  @override
  void endBreak() => endBreakCalls++;
}

// ---------------------------------------------------------------------------
// Minimal signed-in Supabase stubs -- mirrors test/app/router_test.dart so
// buildRouter's redirect logic lands on routeHome instead of routeSignIn.
// ---------------------------------------------------------------------------

class _FakeSession extends Session {
  _FakeSession()
      : super(
          accessToken: 'fake-access',
          tokenType: 'bearer',
          user: const User(
            id: 'fake-user',
            appMetadata: {},
            userMetadata: {},
            aud: 'authenticated',
            createdAt: '2024-01-01T00:00:00.000Z',
          ),
        );
}

class _StubClient implements SupabaseClient {
  @override
  GoTrueClient get auth => _StubAuth();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubAuth implements GoTrueClient {
  @override
  Session? get currentSession => null;

  @override
  Stream<AuthState> get onAuthStateChange => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ---------------------------------------------------------------------------
// Fixed session states used to drive phase transitions.
// ---------------------------------------------------------------------------

const _shortBreakState = FocusSessionState(
  phase: FocusPhase.shortBreak,
  remaining: Duration(minutes: 4),
  isRunning: true,
  completedFocusSessions: 1,
);

const _nextFocusState = FocusSessionState(
  phase: FocusPhase.focus,
  remaining: Duration(minutes: 25),
  isRunning: true,
  completedFocusSessions: 2,
);

const _idleState = FocusSessionState.initial();

// ---------------------------------------------------------------------------
// Test harness helper
// ---------------------------------------------------------------------------

/// Pumps a signed-in [MainApp] wired to [router], with the focus controller
/// overridden by a [_FakeFocusController] seeded at [initialState]. Returns
/// the fake so the test can call [_FakeFocusController.emit] to drive phase
/// transitions.
Future<_FakeFocusController> _pumpSignedIn(
  WidgetTester tester, {
  required GoRouter router,
  required FocusSessionState initialState,
  List<Habit> habits = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final fake = _FakeFocusController(initialState);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        supabaseClientProvider.overrideWith((ref) => _StubClient()),
        fullscreenControllerProvider.overrideWithValue(NoopFullscreenController()),
        focusSessionControllerProvider.overrideWith(() => fake),
        habitsListProvider.overrideWith((ref) async => habits),
      ],
      child: MainApp(router: router),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

/// Builds a minimal always-shown habit for the production-topology regression
/// tests below (mirrors `_habit` in break_screen_test.dart).
Habit _habit({required String name, required bool alwaysShown}) => Habit(
      id: name,
      name: name,
      category: HabitCategory.daily,
      applicableBreakWindow: HabitBreakWindow.both,
      alwaysShown: alwaysShown,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );

GoRouter _signedInRouter() {
  final session = _FakeSession();
  return buildRouter(
    authStateStream: const Stream.empty(),
    currentSessionLookup: () => session,
  );
}

/// Mirrors the location check inside `BreakPresenter._returnToHome`:
/// `currentConfiguration.uri` only reflects declarative matches, not
/// imperative pushes, so `routerDelegate.state.matchedLocation` (built from
/// `currentConfiguration.last`) is used instead.
String _currentLocation(GoRouter router) =>
    router.routerDelegate.state.matchedLocation;

void main() {
  group('BreakPresenter', () {
    testWidgets(
        'a break ending while the user navigated to a pushed route (Habits) '
        'returns to routeHome, clearing that pushed route', (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );
      expect(_currentLocation(router), routeHome);

      // Navigate away to a pushed route while the timer would still be
      // running on Home underneath.
      // Not awaited: GoRouter.push's future only resolves when the pushed
      // route is later popped, which never happens in this test.
      unawaited(router.push(routeHabits));
      await tester.pumpAndSettle();
      expect(_currentLocation(router), routeHabits);
      expect(find.byType(HabitsPage), findsOneWidget);

      // Enter a break -- no navigation yet.
      fake.emit(_shortBreakState);
      await tester.pumpAndSettle();
      expect(_currentLocation(router), routeHabits);

      // Leave the break naturally (advance to the next focus phase). Home
      // now owns the running timer, so ending the break should return there
      // and clear the pushed Habits route rather than stacking a route on
      // top of it.
      fake.emit(_nextFocusState);
      await tester.pumpAndSettle();

      expect(_currentLocation(router), routeHome);
      expect(find.byType(HomePage), findsOneWidget);
      expect(find.byType(HabitsPage), findsNothing);
    });

    testWidgets(
        'a break ending while already on routeHome does NOT re-navigate (no '
        'duplicate match pushed)', (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );
      expect(_currentLocation(router), routeHome);
      final stackDepthBefore =
          router.routerDelegate.currentConfiguration.matches.length;

      fake.emit(_shortBreakState);
      await tester.pumpAndSettle();
      fake.emit(_nextFocusState);
      await tester.pumpAndSettle();

      expect(_currentLocation(router), routeHome);
      expect(
        router.routerDelegate.currentConfiguration.matches.length,
        stackDepthBefore,
        reason: 'no duplicate match should be pushed when already on Home',
      );
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('a transition to idle (Stop pressed) does not navigate',
        (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );
      expect(_currentLocation(router), routeHome);

      fake.emit(_shortBreakState);
      await tester.pumpAndSettle();

      fake.emit(_idleState);
      await tester.pumpAndSettle();

      expect(_currentLocation(router), routeHome);
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('entering a break does not navigate', (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );
      expect(_currentLocation(router), routeHome);

      fake.emit(_shortBreakState);
      await tester.pumpAndSettle();

      expect(_currentLocation(router), routeHome);
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets(
        'leaving a break fades BreakScreen out instead of removing it '
        'instantly: still mounted mid-fade, gone once settled',
        (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );

      fake.emit(_shortBreakState);
      await tester.pumpAndSettle();
      expect(find.byType(BreakScreen), findsOneWidget);

      // Break ends -- BreakScreen should stay mounted through the fade-out
      // rather than vanish on this same frame.
      fake.emit(_nextFocusState);
      await tester.pump();
      // Partial pump, shorter than BreakPresenter's fade duration: catches
      // the overlay mid-transition instead of skipping straight to settled.
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(BreakScreen), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byType(BreakScreen), findsNothing);
    });

    testWidgets(
        'a tap mid-fade-out reaches the underlying page instead of the '
        'stale BreakScreen', (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );

      fake.emit(_shortBreakState);
      await tester.pumpAndSettle();
      expect(find.byType(BreakScreen), findsOneWidget);

      // Break ends naturally -- BreakScreen stays mounted (fading out) but
      // must stop absorbing taps the instant the phase leaves break, well
      // before the fade animation itself finishes.
      fake.emit(_nextFocusState);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(BreakScreen), findsOneWidget);

      // Home (underneath, now visible through the fading overlay) is
      // showing the running timer's Pause control, since _nextFocusState is
      // a running focus phase.
      await tester.tap(find.text('Pause'));
      await tester.pump();

      expect(
        fake.pauseCalls,
        1,
        reason: 'tap should reach Home\'s Pause button beneath the '
            'fading-out overlay, not be swallowed by it',
      );
    });

    testWidgets('BreakScreen stays interactive mid-fade-in', (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );

      // Enter a break -- BreakScreen fades in, but should be tappable from
      // the very first frame, not just once the fade settles.
      fake.emit(_shortBreakState);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(BreakScreen), findsOneWidget);

      await tester.tap(find.text('End break'));
      await tester.pump();

      expect(
        fake.endBreakCalls,
        1,
        reason: 'BreakScreen should still absorb taps mid-fade-in',
      );
    });

    testWidgets(
        'after a break ends naturally, HomePage regains keyboard focus so '
        'the Space shortcut still toggles the timer',
        (tester) async {
      final router = _signedInRouter();
      final fake = await _pumpSignedIn(
        tester,
        router: router,
        initialState: _idleState,
      );

      fake.emit(_shortBreakState);
      await tester.pumpAndSettle();
      expect(find.byType(BreakScreen), findsOneWidget);

      // Break ends naturally, advancing to a running focus phase -- settle
      // the fade fully so BreakScreen is gone and Home is the only overlay
      // entry left.
      fake.emit(_nextFocusState);
      await tester.pumpAndSettle();
      expect(find.byType(BreakScreen), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();

      expect(
        fake.pauseCalls,
        1,
        reason: 'Home\'s FocusNode should have regained primary focus once '
            'the break overlay was gone, so Space reaches its '
            'CallbackShortcuts binding and pauses the running session',
      );
    });

    // -------------------------------------------------------------------------
    // Regression: BreakScreen mounts above the router (see BreakPresenter's
    // class doc), so it has no Navigator-provided Overlay ancestor of its
    // own. The mark-complete IconButtons' tooltips need one to paint --
    // before BreakPresenter supplied its own Overlay, the real app hit
    // "No Overlay widget found" here and the break body failed to build,
    // which is exactly why the screen rendered blank in production. The
    // MaterialApp.home-based harness in break_screen_test.dart never
    // exercised this: pumping BreakScreen as a route gives it a
    // Navigator-provided Overlay for free, masking the gap. These tests
    // mount the real MainApp / MaterialApp.router topology instead, so they
    // fail against pre-fix BreakPresenter and pass once it supplies its own
    // Overlay.
    // -------------------------------------------------------------------------
    group('production topology (regression -- Overlay ancestry)', () {
      testWidgets(
          'break content (habit name, End break, mark-complete control) '
          'renders in the real MaterialApp.router topology', (tester) async {
        final router = _signedInRouter();
        final fake = await _pumpSignedIn(
          tester,
          router: router,
          initialState: _idleState,
          habits: [_habit(name: 'Stretch', alwaysShown: true)],
        );

        fake.emit(_shortBreakState);
        await tester.pumpAndSettle();

        expect(find.text('Stretch'), findsOneWidget);
        expect(find.text('End break'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      });

      testWidgets(
          'pressing Escape ends the break in the real MaterialApp.router '
          'topology', (tester) async {
        final router = _signedInRouter();
        final fake = await _pumpSignedIn(
          tester,
          router: router,
          initialState: _idleState,
          habits: [_habit(name: 'Stretch', alwaysShown: true)],
        );

        fake.emit(_shortBreakState);
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();

        expect(fake.endBreakCalls, 1);
      });
    });
  });
}
