import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pomohabits/app/app.dart';
import 'package:pomohabits/app/router.dart';
import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/core/supabase/auth_providers.dart';
import 'package:pomohabits/features/auth/presentation/sign_in_page.dart';
import 'package:pomohabits/features/home/presentation/home_page.dart';
import 'package:pomohabits/features/insights/presentation/insights_page.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('signed-out cold boot lands on SignInPage', (tester) async {
    final controller = StreamController<AuthState>();
    addTearDown(controller.close);

    final router = buildRouter(
      authStateStream: controller.stream,
      currentSessionLookup: () => null,
    );

    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          supabaseClientProvider.overrideWith((ref) => _StubClient()),
        ],
        child: MainApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
  });

  testWidgets('emitting a session redirects to HomePage', (tester) async {
    final controller = StreamController<AuthState>();
    addTearDown(controller.close);

    Session? session;
    final router = buildRouter(
      authStateStream: controller.stream,
      currentSessionLookup: () => session,
    );

    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          supabaseClientProvider.overrideWith((ref) => _StubClient()),
        ],
        child: MainApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SignInPage), findsOneWidget);

    session = _FakeSession();
    controller.add(AuthState(AuthChangeEvent.signedIn, session));
    await tester.pumpAndSettle();

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(SignInPage), findsNothing);
  });

  testWidgets('/insights resolves for a signed-in user', (tester) async {
    final controller = StreamController<AuthState>();
    addTearDown(controller.close);

    final session = _FakeSession();
    final router = buildRouter(
      authStateStream: controller.stream,
      currentSessionLookup: () => session,
    );

    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          supabaseClientProvider.overrideWith((ref) => _StubClient()),
        ],
        child: MainApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    router.go(routeInsights);
    // Not pumpAndSettle: InsightsPage's async providers never resolve here
    // (the stub client has no rpc() implementation), so its loading spinner
    // keeps animating indefinitely and pumpAndSettle would hang. A route
    // transition settles well within a couple of frames.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(InsightsPage), findsOneWidget);
    expect(find.byType(SignInPage), findsNothing);
  });

  testWidgets('/insights redirects to sign-in when signed out', (tester) async {
    final controller = StreamController<AuthState>();
    addTearDown(controller.close);

    final router = buildRouter(
      authStateStream: controller.stream,
      currentSessionLookup: () => null,
    );

    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          supabaseClientProvider.overrideWith((ref) => _StubClient()),
        ],
        child: MainApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    router.go(routeInsights);
    await tester.pumpAndSettle();

    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.byType(InsightsPage), findsNothing);
  });
}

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

// ---------------------------------------------------------------------------
// Minimal stubs to satisfy supabaseClientProvider without Supabase.initialize.
// Mirrors the pattern from test/core/supabase/auth_providers_test.dart.
// ---------------------------------------------------------------------------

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
