import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/core/supabase/auth_providers.dart';
import 'package:pomohabits/features/settings/presentation/settings_dialog.dart';
import 'package:pomohabits/l10n/app_localizations.dart';

// ---------------------------------------------------------------------------
// Test harness helper
// ---------------------------------------------------------------------------

/// Pumps [SettingsDialog] inside a minimal [MaterialApp] with full l10n, a
/// real [timerConfigProvider] backed by an in-memory [SharedPreferences], and
/// a stubbed [supabaseClientProvider] (the Account section reads the signed-in
/// session and drives sign-out through it). Returns both the container (for
/// provider assertions) and the [_StubAuth] (to assert sign-out calls).
///
/// [signedIn] controls whether the stub reports a current session, mirroring
/// the two real call sites: home_page.dart (always signed in) and
/// sign_in_page.dart (never signed in; the Account section must stay hidden).
Future<(ProviderContainer, _StubAuth)> _pumpSettingsDialog(
  WidgetTester tester, {
  bool signedIn = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final auth = _StubAuth(signedIn: signedIn);
  final stubClient = _StubClient(auth: auth);

  late ProviderContainer container;

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        supabaseClientProvider.overrideWith((ref) => stubClient),
      ],
      child: Builder(
        builder: (context) {
          container = ProviderScope.containerOf(context);
          return const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SettingsDialog(),
            ),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container, auth);
}

/// Enters [text] in the field identified by [key], then submits it via
/// [TextInputAction.done] to trigger persistence.
Future<void> _enterAndSubmit(
  WidgetTester tester,
  ValueKey<String> key,
  String text,
) async {
  await tester.enterText(find.byKey(key), text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// Enters [text] in the field identified by [key], then drops focus entirely
/// to trigger the focus-loss persistence path.
Future<void> _enterAndUnfocus(
  WidgetTester tester,
  ValueKey<String> key,
  String text,
) async {
  await tester.enterText(find.byKey(key), text);
  // Drop focus on the primary focus node — works regardless of scroll position.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  group('SettingsDialog – timer section', () {
    // -----------------------------------------------------------------------
    // Render
    // -----------------------------------------------------------------------

    testWidgets('four timer fields render with default config values',
        (tester) async {
      await _pumpSettingsDialog(tester);

      // Work field seeded with 25 (default).
      final workField = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('timerWorkField')),
          matching: find.byType(EditableText),
        ),
      );
      expect(workField.controller.text, '25');

      // Short break field seeded with 5 (default).
      final shortBreakField = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('timerShortBreakField')),
          matching: find.byType(EditableText),
        ),
      );
      expect(shortBreakField.controller.text, '5');

      // Long break field seeded with 15 (default).
      final longBreakField = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('timerLongBreakField')),
          matching: find.byType(EditableText),
        ),
      );
      expect(longBreakField.controller.text, '15');

      // Sessions field seeded with 4 (default).
      final sessionsField = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('timerSessionsField')),
          matching: find.byType(EditableText),
        ),
      );
      expect(sessionsField.controller.text, '4');
    });

    // -----------------------------------------------------------------------
    // Work field
    // -----------------------------------------------------------------------

    testWidgets(
        'entering 0 in work field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerWorkField')),
        '0',
      );
      await tester.pumpAndSettle();

      // Validation error is visible.
      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      // Provider state is unchanged: still the default 25 min.
      final config = container.read(timerConfigProvider);
      expect(config.workDuration, const Duration(minutes: 25));
    });

    testWidgets(
        'entering 999 in the work field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerWorkField')),
        '999',
      );
      await tester.pumpAndSettle();

      // Validation error is visible.
      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      // Provider state is unchanged.
      final config = container.read(timerConfigProvider);
      expect(config.workDuration, const Duration(minutes: 25));
    });

    testWidgets(
        'entering a valid work value and submitting updates timerConfigProvider',
        (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await _enterAndSubmit(
        tester,
        const ValueKey('timerWorkField'),
        '30',
      );

      // No range error shown.
      expect(find.textContaining('Enter a number between'), findsNothing);

      // Provider updated to the new value.
      final config = container.read(timerConfigProvider);
      expect(config.workDuration, const Duration(minutes: 30));
    });

    testWidgets(
        'entering a valid work value and unfocusing updates timerConfigProvider',
        (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await _enterAndUnfocus(
        tester,
        const ValueKey('timerWorkField'),
        '20',
      );

      final config = container.read(timerConfigProvider);
      expect(config.workDuration, const Duration(minutes: 20));
    });

    // -----------------------------------------------------------------------
    // Short break field
    // -----------------------------------------------------------------------

    testWidgets(
        'entering 0 in short break field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerShortBreakField')),
        '0',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      final config = container.read(timerConfigProvider);
      expect(config.shortBreakDuration, const Duration(minutes: 5));
    });

    testWidgets(
        'entering 999 in the short break field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerShortBreakField')),
        '999',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      final config = container.read(timerConfigProvider);
      expect(config.shortBreakDuration, const Duration(minutes: 5));
    });

    testWidgets(
        'entering a valid short break value and submitting updates timerConfigProvider',
        (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await _enterAndSubmit(
        tester,
        const ValueKey('timerShortBreakField'),
        '10',
      );

      expect(find.textContaining('Enter a number between'), findsNothing);

      final config = container.read(timerConfigProvider);
      expect(config.shortBreakDuration, const Duration(minutes: 10));
    });

    // -----------------------------------------------------------------------
    // Long break field
    // -----------------------------------------------------------------------

    testWidgets(
        'entering 0 in long break field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerLongBreakField')),
        '0',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      final config = container.read(timerConfigProvider);
      expect(config.longBreakDuration, const Duration(minutes: 15));
    });

    testWidgets(
        'entering 999 in the long break field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerLongBreakField')),
        '999',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      final config = container.read(timerConfigProvider);
      expect(config.longBreakDuration, const Duration(minutes: 15));
    });

    testWidgets(
        'entering a valid long break value and submitting updates timerConfigProvider',
        (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await _enterAndSubmit(
        tester,
        const ValueKey('timerLongBreakField'),
        '20',
      );

      expect(find.textContaining('Enter a number between'), findsNothing);

      final config = container.read(timerConfigProvider);
      expect(config.longBreakDuration, const Duration(minutes: 20));
    });

    // -----------------------------------------------------------------------
    // Sessions field
    // -----------------------------------------------------------------------

    testWidgets(
        'entering 0 in sessions field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerSessionsField')),
        '0',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      final config = container.read(timerConfigProvider);
      expect(config.sessionsUntilLongBreak, 4);
    });

    testWidgets(
        'entering 99 in the sessions field shows a range error and does NOT '
        'update timerConfigProvider', (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerSessionsField')),
        '99',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      final config = container.read(timerConfigProvider);
      expect(config.sessionsUntilLongBreak, 4);
    });

    testWidgets(
        'entering a valid sessions value and submitting updates timerConfigProvider',
        (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await _enterAndSubmit(
        tester,
        const ValueKey('timerSessionsField'),
        '6',
      );

      expect(find.textContaining('Enter a number between'), findsNothing);

      final config = container.read(timerConfigProvider);
      expect(config.sessionsUntilLongBreak, 6);
    });

    // -----------------------------------------------------------------------
    // Empty field
    // -----------------------------------------------------------------------

    testWidgets(
        'clearing a field shows a range error and does NOT update timerConfigProvider',
        (tester) async {
      final (container, _) = await _pumpSettingsDialog(tester);

      await tester.enterText(
        find.byKey(const ValueKey('timerWorkField')),
        '',
      );
      await tester.pumpAndSettle();

      // Error visible for the empty field.
      expect(
        find.textContaining('Enter a number between'),
        findsAtLeastNWidgets(1),
      );

      // Provider unchanged.
      final config = container.read(timerConfigProvider);
      expect(config.workDuration, const Duration(minutes: 25));
    });
  });

  group('SettingsDialog – account section', () {
    testWidgets('renders the signed-in name', (tester) async {
      await _pumpSettingsDialog(tester);

      expect(find.text('Signed in as Alice'), findsOneWidget);
    });

    testWidgets(
        'hides the Account section entirely when there is no signed-in '
        'session (e.g. reached from the sign-in page)', (tester) async {
      await _pumpSettingsDialog(tester, signedIn: false);

      expect(find.textContaining('Signed in as'), findsNothing);
      expect(
        find.byKey(const ValueKey('accountSignOutButton')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('accountSignOutEverywhereButton')),
        findsNothing,
      );
    });

    testWidgets(
        'tapping Sign out invokes sign-out with the local scope and shows '
        'no confirmation dialog', (tester) async {
      final (_, auth) = await _pumpSettingsDialog(tester);

      final signOutButton = find.byKey(const ValueKey('accountSignOutButton'));
      await tester.ensureVisible(signOutButton);
      await tester.tap(signOutButton);
      await tester.pumpAndSettle();

      expect(auth.lastSignOutScope, SignOutScope.local);
      expect(find.byKey(const ValueKey('accountSignOutEverywhereConfirmButton')),
          findsNothing);
    });

    testWidgets(
        'tapping Sign out everywhere shows the confirmation dialog without '
        'signing out yet', (tester) async {
      final (_, auth) = await _pumpSettingsDialog(tester);

      final signOutEverywhereButton =
          find.byKey(const ValueKey('accountSignOutEverywhereButton'));
      await tester.ensureVisible(signOutEverywhereButton);
      await tester.tap(signOutEverywhereButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('accountSignOutEverywhereConfirmButton')),
        findsOneWidget,
      );
      expect(auth.signOutCalled, isFalse);
    });

    testWidgets('confirming invokes sign-out with the global scope',
        (tester) async {
      final (_, auth) = await _pumpSettingsDialog(tester);

      final signOutEverywhereButton =
          find.byKey(const ValueKey('accountSignOutEverywhereButton'));
      await tester.ensureVisible(signOutEverywhereButton);
      await tester.tap(signOutEverywhereButton);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('accountSignOutEverywhereConfirmButton')),
      );
      await tester.pumpAndSettle();

      expect(auth.lastSignOutScope, SignOutScope.global);
    });

    testWidgets('cancelling closes the confirmation without signing out',
        (tester) async {
      final (_, auth) = await _pumpSettingsDialog(tester);

      final signOutEverywhereButton =
          find.byKey(const ValueKey('accountSignOutEverywhereButton'));
      await tester.ensureVisible(signOutEverywhereButton);
      await tester.tap(signOutEverywhereButton);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('accountSignOutEverywhereCancelButton')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('accountSignOutEverywhereConfirmButton')),
        findsNothing,
      );
      expect(auth.signOutCalled, isFalse);
    });
  });
}

// ---------------------------------------------------------------------------
// Hand-rolled stubs - no mocking library, mirrors auth_controller_test.dart
// ---------------------------------------------------------------------------

class _StubClient implements SupabaseClient {
  _StubClient({required this.auth});

  @override
  final _StubAuth auth;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubAuth implements GoTrueClient {
  _StubAuth({this.signedIn = true});

  final bool signedIn;
  bool signOutCalled = false;
  SignOutScope? lastSignOutScope;

  @override
  Stream<AuthState> get onAuthStateChange => const Stream.empty();

  @override
  Session? get currentSession => signedIn ? _FakeSession() : null;

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    signOutCalled = true;
    lastSignOutScope = scope;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSession extends Session {
  _FakeSession()
      : super(
          accessToken: 'fake-access',
          tokenType: 'bearer',
          user: const User(
            id: 'fake-user',
            appMetadata: {},
            userMetadata: {'full_name': 'Alice'},
            aud: 'authenticated',
            createdAt: '2024-01-01T00:00:00.000Z',
          ),
        );
}
