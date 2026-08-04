import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pomohabits/app/router.dart';
import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/core/supabase/auth_providers.dart';
import 'package:pomohabits/features/focus/focus_session.dart';
import 'package:pomohabits/features/focus/focus_session_controller.dart';
import 'package:pomohabits/features/home/presentation/home_page.dart';
import 'package:pomohabits/l10n/app_localizations.dart';

// ---------------------------------------------------------------------------
// No-op ticker -- prevents `start()` from scheduling a real Timer.periodic,
// which would otherwise outlive the test and fail the pending-timer check
// (mirrors the FakeTickerFactory pattern in focus_session_controller_test.dart).
// ---------------------------------------------------------------------------

class _NoopTickerHandle implements TickerHandle {
  @override
  void cancel() {}
}

TickerHandle _noopTicker(void Function() onTick) => _NoopTickerHandle();

// ---------------------------------------------------------------------------
// Test harness helpers
// ---------------------------------------------------------------------------

/// Pumps [HomePage] directly (no router at all), so any code path that tries
/// to navigate would throw for lack of a GoRouter ancestor -- since Starting
/// a session must not navigate anywhere (S-14/cert-builder-phase-2 merged
/// the former Focus screen into Home), the absence of a router is itself a
/// regression guard, not just a simplification.
///
/// Pass [focusState] to seed a [_FakeFocusController] (for precise
/// start/pause/resume/stop call counts); omit it to use the real
/// [FocusSessionController] (for tests that need an actual phase
/// transition), pairing it with [tickerOverride] to avoid a live Timer.
Future<_FakeFocusController?> _pumpHomePage(
  WidgetTester tester, {
  required _FakeSession session,
  required _StubClient stubClient,
  FocusSessionState? focusState,
  bool tickerOverride = false,
  Map<String, Object> initialPrefs = const {},
  void Function(ProviderContainer)? captureContainer,
  SharedPreferences? prefsOverride,
}) async {
  SharedPreferences prefs;
  if (prefsOverride != null) {
    prefs = prefsOverride;
  } else {
    SharedPreferences.setMockInitialValues(initialPrefs);
    prefs = await SharedPreferences.getInstance();
  }

  _FakeFocusController? fake;
  final overrides = [
    currentSessionProvider.overrideWithValue(session),
    supabaseClientProvider.overrideWith((ref) => stubClient),
    sharedPreferencesProvider.overrideWithValue(prefs),
  ];
  if (focusState != null) {
    fake = _FakeFocusController(focusState);
    overrides.add(focusSessionControllerProvider.overrideWith(() => fake!));
  }
  if (tickerOverride) {
    overrides.add(tickerFactoryProvider.overrideWithValue(_noopTicker));
  }

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: Builder(
        builder: (context) {
          captureContainer?.call(ProviderScope.containerOf(context));
          return const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: HomePage(),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

const _runningState = FocusSessionState(
  phase: FocusPhase.focus,
  remaining: Duration(minutes: 20, seconds: 5),
  isRunning: true,
  completedFocusSessions: 0,
);

const _pausedState = FocusSessionState(
  phase: FocusPhase.focus,
  remaining: Duration(minutes: 18, seconds: 30),
  isRunning: false,
  completedFocusSessions: 0,
);

/// A minimal [SharedPreferences] stub whose [setString] always throws.
/// [getString] returns null so [FocusTaskLabelNotifier.build] yields ''.
/// All other methods are routed to [noSuchMethod] which throws by default;
/// those paths are never reached by the test.
class _ThrowingPrefs implements SharedPreferences {
  @override
  String? getString(String key) => null;

  @override
  Future<bool> setString(String key, String value) async =>
      throw Exception('write failed');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A minimal [SharedPreferences] stub whose [setString] returns a [Future]
/// that only settles when [failPendingWrite] is called, letting a test
/// dispose the widget tree while the write is still in flight before
/// deciding how it resolves. [getString] returns null so
/// [FocusTaskLabelNotifier.build] yields ''. All other methods are routed to
/// [noSuchMethod] which throws by default; those paths are never reached by
/// the test.
class _DeferredThrowingPrefs implements SharedPreferences {
  final Completer<bool> _pendingWrite = Completer<bool>();

  @override
  String? getString(String key) => null;

  @override
  Future<bool> setString(String key, String value) => _pendingWrite.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  void failPendingWrite() {
    _pendingWrite.completeError(Exception('write failed'));
  }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  group('HomePage', () {
    testWidgets('greeting shows only the first name from session metadata', (
      tester,
    ) async {
      final session = _FakeSession(
        fullName: 'Test User',
        email: 'test@example.com',
      );
      final stub = _StubClient(auth: _StubAuth());
      await _pumpHomePage(tester, session: session, stubClient: stub);

      // homeGreeting renders "Hello, Test" in en locale -- the hero drops
      // the raw email and shows the first name only (quick win 8).
      expect(find.text('Hello, Test'), findsOneWidget);
    });

    testWidgets(
      'sign-out action lives in the overflow menu and calls signOut on '
      'the stub',
      (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final auth = _StubAuth();
        final stub = _StubClient(auth: auth);
        await _pumpHomePage(tester, session: session, stubClient: stub);

        // Open the overflow menu.
        await tester.tap(find.byWidgetPredicate((w) => w is PopupMenuButton));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Sign out'));
        await tester.pump();

        expect(auth.signOutCallCount, 1);
      },
    );

    testWidgets('Habits button pushes /habits so back navigation is possible', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final session = _FakeSession(
        fullName: 'Test User',
        email: 'test@example.com',
      );
      final stub = _StubClient(auth: _StubAuth());

      // Minimal router: /home -> HomePage, /habits -> probe scaffold.
      // No redirect guard needed; the test starts directly at /home.
      final router = GoRouter(
        initialLocation: routeHome,
        routes: [
          GoRoute(
            path: routeHome,
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: routeHabits,
            builder: (context, state) => Scaffold(
              appBar: AppBar(),
              body: const SizedBox(key: ValueKey('habitsProbe')),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentSessionProvider.overrideWithValue(session),
            supabaseClientProvider.overrideWith((ref) => stub),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap the Habits icon button on the home AppBar.
      await tester.tap(find.widgetWithIcon(IconButton, Icons.checklist));
      await tester.pumpAndSettle();

      // The probe scaffold is now on screen (push succeeded).
      expect(find.byKey(const ValueKey('habitsProbe')), findsOneWidget);

      // A back button is present because /habits was pushed on top of /home.
      expect(find.byType(BackButton), findsOneWidget);
    });

    group('idle state', () {
      testWidgets('shows work duration preview (25:00) not 00:00', (
        tester,
      ) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(tester, session: session, stubClient: stub);

        expect(find.text('25:00'), findsOneWidget);
        expect(find.text('00:00'), findsNothing);
      });

      testWidgets('shows the Start focus session button', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(tester, session: session, stubClient: stub);

        expect(find.text('Start focus session'), findsOneWidget);
      });

      testWidgets('Start renders as a FilledButton, not an ElevatedButton', (
        tester,
      ) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(tester, session: session, stubClient: stub);

        expect(find.byType(FilledButton), findsOneWidget);
        expect(find.byType(ElevatedButton), findsNothing);
      });

      testWidgets('does not show Pause, Resume, or Stop buttons', (
        tester,
      ) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(tester, session: session, stubClient: stub);

        expect(find.text('Pause'), findsNothing);
        expect(find.text('Resume'), findsNothing);
        expect(find.text('Stop'), findsNothing);
      });

      testWidgets(
        'tapping Start starts the session and shows the timer inline, '
        'without navigating',
        (tester) async {
          final session = _FakeSession(
            fullName: 'Test User',
            email: 'test@example.com',
          );
          final stub = _StubClient(auth: _StubAuth());
          late ProviderContainer container;
          await _pumpHomePage(
            tester,
            session: session,
            stubClient: stub,
            tickerOverride: true,
            captureContainer: (c) => container = c,
          );

          // No router is wired up (see _pumpHomePage doc): if Start still
          // tried to push a route, this would throw instead of passing.
          await tester.tap(find.text('Start focus session'));
          await tester.pumpAndSettle();

          expect(
            container.read(focusSessionControllerProvider).phase,
            FocusPhase.focus,
          );
          expect(find.text('Start focus session'), findsNothing);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(find.text('Pause'), findsOneWidget);
        },
      );

      testWidgets(
        'typing a focus task and pressing Start persists the label and '
        'starts the session inline, without navigating',
        (tester) async {
          final session = _FakeSession(
            fullName: 'Test User',
            email: 'test@example.com',
          );
          final stub = _StubClient(auth: _StubAuth());
          late ProviderContainer container;
          await _pumpHomePage(
            tester,
            session: session,
            stubClient: stub,
            tickerOverride: true,
            captureContainer: (c) => container = c,
          );

          await tester.enterText(
            find.byKey(const ValueKey('focusTaskField')),
            'Write Q3 report',
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Start focus session'));
          await tester.pumpAndSettle();

          expect(container.read(focusTaskLabelProvider), 'Write Q3 report');
          expect(
            container.read(focusSessionControllerProvider).phase,
            FocusPhase.focus,
          );
          expect(find.byKey(const ValueKey('focusTaskField')), findsOneWidget);
        },
      );
    });

    testWidgets(
      'a session already in progress renders the running timer immediately, '
      'without restarting it',
      (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        // The live remaining time and running controls show immediately --
        // Home has no separate "resume" affordance to tap, because a
        // session in progress simply IS the running body.
        expect(find.text('20:05'), findsOneWidget);
        expect(find.text('Start focus session'), findsNothing);
        expect(find.text('Pause'), findsOneWidget);
        expect(fake!.startCalls, 0);
      },
    );

    group('running focus state', () {
      testWidgets('shows formatted remaining time (20:05)', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        expect(find.text('20:05'), findsOneWidget);
      });

      testWidgets('shows Pause and Stop buttons', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        expect(find.text('Pause'), findsOneWidget);
        expect(find.text('Stop'), findsOneWidget);
      });

      testWidgets('does not show Start or Resume', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        expect(find.text('Start focus session'), findsNothing);
        expect(find.text('Resume'), findsNothing);
      });

      testWidgets('tapping Pause calls controller.pause()', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        await tester.tap(find.text('Pause'));
        await tester.pump();

        expect(fake!.pauseCalls, 1);
      });

      testWidgets('tapping Stop calls controller.stop()', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        await tester.tap(find.text('Stop'));
        await tester.pump();

        expect(fake!.stopCalls, 1);
      });

      testWidgets(
        'reflects elapsed fraction of the configured work duration',
        (tester) async {
          // Default work duration is 25:00 (1500s); 20:05 remaining means
          // 295s elapsed, i.e. 295 / 1500.
          final session = _FakeSession(
            fullName: 'Test User',
            email: 'test@example.com',
          );
          final stub = _StubClient(auth: _StubAuth());
          await _pumpHomePage(
            tester,
            session: session,
            stubClient: stub,
            focusState: _runningState,
          );

          final ring = tester.widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          );
          expect(ring.value, closeTo(295 / 1500, 0.0001));
        },
      );
    });

    group('paused state', () {
      testWidgets('shows formatted remaining time (18:30)', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _pausedState,
        );

        expect(find.text('18:30'), findsOneWidget);
      });

      testWidgets('shows Resume and Stop buttons', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _pausedState,
        );

        expect(find.text('Resume'), findsOneWidget);
        expect(find.text('Stop'), findsOneWidget);
      });

      testWidgets('does not show Start or Pause', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _pausedState,
        );

        expect(find.text('Start focus session'), findsNothing);
        expect(find.text('Pause'), findsNothing);
      });

      testWidgets('tapping Resume calls controller.resume()', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _pausedState,
        );

        await tester.tap(find.text('Resume'));
        await tester.pump();

        expect(fake!.resumeCalls, 1);
      });

      testWidgets('tapping Stop calls controller.stop()', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _pausedState,
        );

        await tester.tap(find.text('Stop'));
        await tester.pump();

        expect(fake!.stopCalls, 1);
      });
    });

    group('cycle position label', () {
      testWidgets('shows "Session 1 of 4" for the first session of the cycle', (
        tester,
      ) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        expect(find.text('Session 1 of 4'), findsOneWidget);
      });

      testWidgets('wraps back to "Session 1 of 4" after a full cycle', (
        tester,
      ) async {
        // completedFocusSessions: 4 means 4 whole sessions (a full cycle,
        // the default sessionsUntilLongBreak) have finished, so the session
        // now in progress is the first of the next cycle.
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: const FocusSessionState(
            phase: FocusPhase.focus,
            remaining: Duration(minutes: 20, seconds: 5),
            isRunning: true,
            completedFocusSessions: 4,
          ),
        );

        expect(find.text('Session 1 of 4'), findsOneWidget);
      });

      testWidgets('does not replace the short/long break labels', (
        tester,
      ) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: const FocusSessionState(
            phase: FocusPhase.shortBreak,
            remaining: Duration(minutes: 4),
            isRunning: true,
            completedFocusSessions: 1,
          ),
        );

        expect(find.text('Short break'), findsOneWidget);
        expect(find.textContaining('Session'), findsNothing);
      });
    });

    group('focus task field', () {
      testWidgets('renders in idle state', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(tester, session: session, stubClient: stub);

        expect(find.byKey(const ValueKey('focusTaskField')), findsOneWidget);
      });

      testWidgets('renders in running state', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        expect(find.byKey(const ValueKey('focusTaskField')), findsOneWidget);
      });

      testWidgets('pre-fills from a stored label', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          initialPrefs: {'focus_task_label': 'Write Q3 report'},
        );

        final field = tester.widget<TextField>(
          find.byKey(const ValueKey('focusTaskField')),
        );
        expect(field.controller!.text, 'Write Q3 report');
      });

      testWidgets('entering text updates the provider and persists the key', (
        tester,
      ) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        late ProviderContainer container;
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          captureContainer: (c) => container = c,
        );

        await tester.enterText(
          find.byKey(const ValueKey('focusTaskField')),
          'Write Q3 report',
        );
        await tester.pumpAndSettle();

        expect(container.read(focusTaskLabelProvider), 'Write Q3 report');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('focus_task_label'), 'Write Q3 report');
      });

      testWidgets('clear button is absent when the field is empty', (
        tester,
      ) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(tester, session: session, stubClient: stub);

        expect(find.byIcon(Icons.clear), findsNothing);
      });

      testWidgets(
        'clear button is present when non-empty and clears field and provider',
        (tester) async {
          final session = _FakeSession(
            fullName: 'Test User',
            email: 'test@example.com',
          );
          final stub = _StubClient(auth: _StubAuth());
          late ProviderContainer container;
          await _pumpHomePage(
            tester,
            session: session,
            stubClient: stub,
            initialPrefs: {'focus_task_label': 'Write Q3 report'},
            captureContainer: (c) => container = c,
          );

          expect(find.byIcon(Icons.clear), findsOneWidget);

          await tester.tap(find.byIcon(Icons.clear));
          await tester.pumpAndSettle();

          expect(find.byIcon(Icons.clear), findsNothing);
          final field = tester.widget<TextField>(
            find.byKey(const ValueKey('focusTaskField')),
          );
          expect(field.controller!.text, '');
          expect(container.read(focusTaskLabelProvider), '');
        },
      );

      testWidgets('input past 80 characters is truncated', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        await _pumpHomePage(tester, session: session, stubClient: stub);

        await tester.enterText(
          find.byKey(const ValueKey('focusTaskField')),
          'a' * 200,
        );
        await tester.pumpAndSettle();

        final field = tester.widget<TextField>(
          find.byKey(const ValueKey('focusTaskField')),
        );
        expect(field.controller!.text.length, 80);
      });

      testWidgets(
        'a persistence failure shows the save-error SnackBar and resyncs '
        'the field to the reverted value',
        (tester) async {
          final session = _FakeSession(
            fullName: 'Test User',
            email: 'test@example.com',
          );
          final stub = _StubClient(auth: _StubAuth());
          await _pumpHomePage(
            tester,
            session: session,
            stubClient: stub,
            prefsOverride: _ThrowingPrefs(),
          );

          await tester.enterText(
            find.byKey(const ValueKey('focusTaskField')),
            'Write Q3 report',
          );
          await tester.pumpAndSettle();

          expect(
            find.text('Could not save the focus task. Try again.'),
            findsOneWidget,
          );
          final field = tester.widget<TextField>(
            find.byKey(const ValueKey('focusTaskField')),
          );
          expect(field.controller!.text, '');
        },
      );

      testWidgets(
        'disposing the field while a write is in flight does not throw '
        'when that write later fails',
        (tester) async {
          final session = _FakeSession(
            fullName: 'Test User',
            email: 'test@example.com',
          );
          final stub = _StubClient(auth: _StubAuth());
          final prefs = _DeferredThrowingPrefs();
          await _pumpHomePage(
            tester,
            session: session,
            stubClient: stub,
            prefsOverride: prefs,
          );

          await tester.enterText(
            find.byKey(const ValueKey('focusTaskField')),
            'Write Q3 report',
          );
          await tester.pump();

          // Swap out the whole widget tree, disposing the field (and its
          // TextEditingController) while the write above is still pending.
          await tester.pumpWidget(const SizedBox());

          // Resolve the pending write's failure now that the field is
          // disposed. If the mounted guard in _persist's catch block were
          // not the first thing it does, this would throw: setState on an
          // unmounted State, or use of a disposed TextEditingController.
          prefs.failPendingWrite();
          await tester.pump();
          await tester.pumpAndSettle();
        },
      );
    });

    group('Space keyboard shortcut', () {
      testWidgets('idle + Space starts the session', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        late ProviderContainer container;
        await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          tickerOverride: true,
          captureContainer: (c) => container = c,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();

        expect(
          container.read(focusSessionControllerProvider).phase,
          FocusPhase.focus,
        );
      });

      testWidgets('running + Space pauses the session', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _runningState,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();

        expect(fake!.pauseCalls, 1);
      });

      testWidgets('paused + Space resumes the session', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: _pausedState,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();

        expect(fake!.resumeCalls, 1);
      });

      testWidgets(
        'Space while the focus task field has focus types a space instead '
        'of toggling the timer',
        (tester) async {
          final session = _FakeSession(
            fullName: 'Test User',
            email: 'test@example.com',
          );
          final stub = _StubClient(auth: _StubAuth());
          final fake = await _pumpHomePage(
            tester,
            session: session,
            stubClient: stub,
            focusState: const FocusSessionState.initial(),
          );

          // Focus the field the way a real user would (a tap), then send a
          // raw hardware Space key -- exercising the same primaryFocus guard
          // a physical keypress would hit. (`tester.enterText` itself goes
          // through the mocked platform text-input channel, not a key event,
          // and per EditableText's own docs `tester.sendKeyEvent` does not
          // drive that channel in a test -- see the `enter`-key caveat at
          // editable_text.dart:1491 -- so the typed character can't be
          // observed this way here; ordinary typing is unaffected because
          // this change never touches FocusTaskField's onChanged path.)
          await tester.tap(find.byKey(const ValueKey('focusTaskField')));
          await tester.pump();

          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pumpAndSettle();

          // The guard kept the shortcut from firing while the field had
          // focus -- the one thing this test exists to prove.
          expect(fake!.startCalls, 0);

          // Ordinary typing (including a space) still reaches the field via
          // its normal onChanged path, unaffected by the shortcut above.
          await tester.enterText(
            find.byKey(const ValueKey('focusTaskField')),
            'a b',
          );
          await tester.pumpAndSettle();
          final field = tester.widget<TextField>(
            find.byKey(const ValueKey('focusTaskField')),
          );
          expect(field.controller!.text, 'a b');
        },
      );

      testWidgets('Space during a break phase does nothing', (tester) async {
        final session = _FakeSession(
          fullName: 'Test User',
          email: 'test@example.com',
        );
        final stub = _StubClient(auth: _StubAuth());
        final fake = await _pumpHomePage(
          tester,
          session: session,
          stubClient: stub,
          focusState: const FocusSessionState(
            phase: FocusPhase.shortBreak,
            remaining: Duration(minutes: 4),
            isRunning: true,
            completedFocusSessions: 1,
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();

        expect(fake!.startCalls, 0);
        expect(fake.pauseCalls, 0);
        expect(fake.resumeCalls, 0);
      });
    });
  });
}

// ---------------------------------------------------------------------------
// Hand-rolled stubs - no mocking library, mirrors auth_controller_test.dart
// ---------------------------------------------------------------------------

class _FakeSession extends Session {
  _FakeSession({required String fullName, required String email})
    : super(
        accessToken: 'fake-access',
        tokenType: 'bearer',
        user: User(
          id: 'fake-user',
          appMetadata: const {},
          userMetadata: {'full_name': fullName},
          aud: 'authenticated',
          createdAt: '2024-01-01T00:00:00.000Z',
          email: email,
        ),
      );
}

class _StubClient implements SupabaseClient {
  _StubClient({required this.auth});

  @override
  final _StubAuth auth;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Fake [FocusSessionController]: fixes the watched state and records which
/// control methods were invoked, so a test can assert e.g. that Home never
/// restarts an already-running session, or that tapping Pause/Resume/Stop
/// reaches the notifier (mirrors the fake in the former focus_page_test.dart).
class _FakeFocusController extends FocusSessionController {
  _FakeFocusController(this._state);

  final FocusSessionState _state;
  int startCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;
  int stopCalls = 0;

  @override
  FocusSessionState build() => _state;

  @override
  void start() => startCalls++;

  @override
  void pause() => pauseCalls++;

  @override
  void resume() => resumeCalls++;

  @override
  void stop() => stopCalls++;
}

class _StubAuth implements GoTrueClient {
  int signOutCallCount = 0;

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    signOutCallCount++;
  }

  @override
  Stream<AuthState> get onAuthStateChange => const Stream.empty();

  @override
  Session? get currentSession => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
