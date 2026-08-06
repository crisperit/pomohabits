import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/features/focus/focus_session.dart';
import 'package:pomohabits/features/focus/focus_session_controller.dart';
import 'package:pomohabits/features/focus/presentation/focus_timer_view.dart';
import 'package:pomohabits/l10n/app_localizations.dart';

/// Fake [FocusSessionController] that holds a fixed state.
///
/// Mirrors `_FakeFocusController` in break_screen_test.dart -- only [build]
/// matters here, since this test never taps the pause/resume/stop controls.
class _FakeFocusController extends FocusSessionController {
  _FakeFocusController(this._state);

  final FocusSessionState _state;

  @override
  FocusSessionState build() => _state;

  @override
  void start() {}

  @override
  void pause() {}

  @override
  void resume() {}

  @override
  void stop() {}

  @override
  void reset() {}
}

/// A focus-phase session state, one session into the cycle (so the counter
/// reads "2 of/z 4" against the default `TimerConfig`).
const _focusState = FocusSessionState(
  phase: FocusPhase.focus,
  remaining: Duration(minutes: 25),
  isRunning: true,
  completedFocusSessions: 1,
);

/// Pumps [FocusTimerView] under [locale] with a minimal provider setup.
Future<void> _pump(WidgetTester tester, {required Locale locale}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        focusSessionControllerProvider.overrideWith(
          () => _FakeFocusController(_focusState),
        ),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: FocusTimerView()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('FocusTimerView', () {
    // Regression test: the focus phase's "Session N of M" label used to be
    // built with raw Dart string interpolation instead of going through
    // AppLocalizations, so it stayed in English regardless of locale. This
    // pins the Polish locale so a future hardcoded literal fails here too.
    testWidgets('renders the Polish session-counter text under the pl locale',
        (tester) async {
      await _pump(tester, locale: const Locale('pl'));

      expect(find.text('Sesja 2 z 4'), findsOneWidget);
    });

    testWidgets('renders the English session-counter text under the en locale',
        (tester) async {
      await _pump(tester, locale: const Locale('en'));

      expect(find.text('Session 2 of 4'), findsOneWidget);
    });
  });
}
