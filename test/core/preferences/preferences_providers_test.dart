import 'dart:convert';

// Not unused: this re-exports package:characters, which supplies the
// `.characters` extension the emoji-truncation assertions below use. Do not
// remove even though nothing else in this file appears to reference
// `material.dart` directly.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pomohabits/core/preferences/preferences_providers.dart';
import 'package:pomohabits/features/focus/timer_config.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Builds a [ProviderContainer] with [SharedPreferences] pre-seeded with
/// [initialValues] and overrides [sharedPreferencesProvider] accordingly.
Future<ProviderContainer> makeContainer({
  Map<String, Object> initialValues = const {},
}) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(initialValues);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
    ],
  );
  return container;
}

/// A minimal [SharedPreferences] stub whose [setString] always throws.
/// [getString] returns null so [TimerConfigNotifier.build] yields defaults.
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

/// A minimal [SharedPreferences] stub whose [remove] always throws.
/// [getString] returns [storedLabel] so [FocusTaskLabelNotifier.build] loads
/// a seeded value. All other methods are routed to [noSuchMethod] which
/// throws by default; those paths are never reached by the test.
class _ThrowingRemovePrefs implements SharedPreferences {
  _ThrowingRemovePrefs(this.storedLabel);

  final String storedLabel;

  @override
  String? getString(String key) => storedLabel;

  @override
  Future<bool> remove(String key) async => throw Exception('remove failed');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A minimal [SharedPreferences] stub whose [setString] throws on its first
/// invocation and succeeds on every call after that. [getString] returns
/// null so [FocusTaskLabelNotifier.build] yields ''. All other methods are
/// routed to [noSuchMethod] which throws by default; those paths are never
/// reached by the test.
class _ThrowsOnceThenSucceedsPrefs implements SharedPreferences {
  int _setStringCalls = 0;

  @override
  String? getString(String key) => null;

  @override
  Future<bool> setString(String key, String value) async {
    _setStringCalls++;
    if (_setStringCalls == 1) {
      throw Exception('write failed');
    }
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  group('TimerConfigNotifier', () {
    test('returns defaults when timer_config key is absent', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      final config = container.read(timerConfigProvider);
      expect(config, equals(const TimerConfig.defaults()));
    });

    test('loads a previously stored valid config', () async {
      const stored = TimerConfig(
        workDuration: Duration(minutes: 30),
        shortBreakDuration: Duration(minutes: 8),
        longBreakDuration: Duration(minutes: 20),
        sessionsUntilLongBreak: 6,
      );
      final container = await makeContainer(
        initialValues: {
          'timer_config': jsonEncode(stored.toJson()),
        },
      );
      addTearDown(container.dispose);

      final config = container.read(timerConfigProvider);
      expect(config, equals(stored));
    });

    test('returns defaults when stored value is malformed JSON', () async {
      final container = await makeContainer(
        initialValues: {'timer_config': 'not-valid-json{{{'},
      );
      addTearDown(container.dispose);

      final config = container.read(timerConfigProvider);
      expect(config, equals(const TimerConfig.defaults()));
    });

    test('returns defaults when stored JSON is not a map', () async {
      final container = await makeContainer(
        initialValues: {'timer_config': jsonEncode([1, 2, 3])},
      );
      addTearDown(container.dispose);

      final config = container.read(timerConfigProvider);
      expect(config, equals(const TimerConfig.defaults()));
    });

    test('returns defaults when stored value is an empty string', () async {
      final container = await makeContainer(
        initialValues: {'timer_config': ''},
      );
      addTearDown(container.dispose);

      final config = container.read(timerConfigProvider);
      expect(config, equals(const TimerConfig.defaults()));
    });

    test('set() updates state immediately (optimistic)', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      const newConfig = TimerConfig(
        workDuration: Duration(minutes: 45),
        shortBreakDuration: Duration(minutes: 10),
        longBreakDuration: Duration(minutes: 25),
        sessionsUntilLongBreak: 3,
      );

      await container.read(timerConfigProvider.notifier).set(newConfig);

      expect(container.read(timerConfigProvider), equals(newConfig));
    });

    test('set() persists the config so a new container reads it back', () async {
      // First container: write a new config.
      final container1 = await makeContainer();
      addTearDown(container1.dispose);

      const newConfig = TimerConfig(
        workDuration: Duration(minutes: 50),
        shortBreakDuration: Duration(minutes: 10),
        longBreakDuration: Duration(minutes: 30),
        sessionsUntilLongBreak: 2,
      );
      await container1.read(timerConfigProvider.notifier).set(newConfig);

      // Read raw prefs to verify the key was written.
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('timer_config');
      expect(raw, isNotNull);

      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      final restored = TimerConfig.fromJson(decoded);
      expect(restored, equals(newConfig));
    });

    test('set() reverts state and rethrows when setString throws', () async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(_ThrowingPrefs()),
        ],
      );
      addTearDown(container.dispose);

      // build() calls getString which returns null, so state is defaults.
      final previous = container.read(timerConfigProvider);
      expect(previous, equals(const TimerConfig.defaults()));

      const newConfig = TimerConfig(
        workDuration: Duration(minutes: 45),
        shortBreakDuration: Duration(minutes: 10),
        longBreakDuration: Duration(minutes: 25),
        sessionsUntilLongBreak: 3,
      );

      // set() must rethrow the write failure.
      await expectLater(
        container.read(timerConfigProvider.notifier).set(newConfig),
        throwsA(isA<Exception>()),
      );

      // State must have rolled back to the previous value.
      expect(container.read(timerConfigProvider), equals(previous));
    });

    test('set() with clamped values stores valid JSON that round-trips', () async {
      final container = await makeContainer(
        initialValues: {
          'timer_config': jsonEncode({
            'workMinutes': 25,
            'shortBreakMinutes': 5,
            'longBreakMinutes': 15,
            'sessionsUntilLongBreak': 4,
          }),
        },
      );
      addTearDown(container.dispose);

      // Overwrite with new valid config.
      const updated = TimerConfig(
        workDuration: Duration(minutes: 20),
        shortBreakDuration: Duration(minutes: 5),
        longBreakDuration: Duration(minutes: 15),
        sessionsUntilLongBreak: 4,
      );
      await container.read(timerConfigProvider.notifier).set(updated);

      expect(container.read(timerConfigProvider), equals(updated));
    });
  });

  group('FocusTaskLabelNotifier', () {
    test('returns empty string when focus_task_label key is absent', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      final label = container.read(focusTaskLabelProvider);
      expect(label, equals(''));
    });

    test('loads a previously stored value', () async {
      final container = await makeContainer(
        initialValues: {'focus_task_label': 'Write Q3 report'},
      );
      addTearDown(container.dispose);

      final label = container.read(focusTaskLabelProvider);
      expect(label, equals('Write Q3 report'));
    });

    test('set() trims surrounding whitespace', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      await container.read(focusTaskLabelProvider.notifier).set('  hello  ');

      expect(container.read(focusTaskLabelProvider), equals('hello'));
    });

    test('set() truncates past 80 grapheme clusters', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      final long = 'a' * 100;
      await container.read(focusTaskLabelProvider.notifier).set(long);

      final label = container.read(focusTaskLabelProvider);
      expect(label.length, equals(80));
      expect(label, equals('a' * 80));
    });

    test(
      'set() truncates emoji labels without splitting a grapheme cluster',
      () async {
        final container = await makeContainer();
        addTearDown(container.dispose);

        // 79 plain characters plus a family emoji (a ZWJ sequence built
        // from multiple surrogate-pair codepoints, so it is one grapheme
        // cluster but several UTF-16 code units) straddling the
        // 80-grapheme boundary.
        const familyEmoji =
            '\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}'; // man-woman-girl
        final input = ('a' * 79) + familyEmoji;
        await container.read(focusTaskLabelProvider.notifier).set(input);

        final label = container.read(focusTaskLabelProvider);
        expect(label.characters.length, equals(80));
        // The trailing grapheme cluster is the full, intact emoji rather
        // than a broken half of its surrogate pairs.
        expect(label.characters.last, equals(familyEmoji));
      },
    );

    test("set('') clears state and removes the stored key", () async {
      final container = await makeContainer(
        initialValues: {'focus_task_label': 'Write Q3 report'},
      );
      addTearDown(container.dispose);

      await container.read(focusTaskLabelProvider.notifier).set('');

      expect(container.read(focusTaskLabelProvider), equals(''));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('focus_task_label'), isNull);
    });

    test("set('   ') clears state and removes the stored key", () async {
      final container = await makeContainer(
        initialValues: {'focus_task_label': 'Write Q3 report'},
      );
      addTearDown(container.dispose);

      await container.read(focusTaskLabelProvider.notifier).set('   ');

      expect(container.read(focusTaskLabelProvider), equals(''));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('focus_task_label'), isNull);
    });

    test('set() reverts state and rethrows when setString throws', () async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(_ThrowingPrefs()),
        ],
      );
      addTearDown(container.dispose);

      // build() calls getString which returns null, so state is ''.
      final previous = container.read(focusTaskLabelProvider);
      expect(previous, equals(''));

      await expectLater(
        container.read(focusTaskLabelProvider.notifier).set('new task'),
        throwsA(isA<Exception>()),
      );

      expect(container.read(focusTaskLabelProvider), equals(previous));
    });

    test('set(\'\') reverts state and rethrows when prefs.remove throws',
        () async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            _ThrowingRemovePrefs('Write Q3 report'),
          ),
        ],
      );
      addTearDown(container.dispose);

      // build() calls getString which returns the seeded label.
      final previous = container.read(focusTaskLabelProvider);
      expect(previous, equals('Write Q3 report'));

      // set('') normalizes to '', which removes the key -- and that remove
      // throws.
      await expectLater(
        container.read(focusTaskLabelProvider.notifier).set(''),
        throwsA(isA<Exception>()),
      );

      // State must have rolled back to the previously loaded label.
      expect(container.read(focusTaskLabelProvider), equals(previous));
    });

    test(
      'a failed set() does not revert state a later set() already advanced, '
      'but still rethrows to its own caller',
      () async {
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              _ThrowsOnceThenSucceedsPrefs(),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(focusTaskLabelProvider.notifier);

        // build() calls getString which returns null, so state starts at ''.
        expect(container.read(focusTaskLabelProvider), equals(''));

        // Neither call is awaited yet, so both state updates (each
        // synchronous at the top of set()) land before either write
        // settles: callA's write is queued first and fails; callB's write
        // is chained behind it and succeeds.
        final callA = notifier.set('first');
        final callB = notifier.set('second');

        // callA's write failure must still surface to its own caller.
        await expectLater(callA, throwsA(isA<Exception>()));
        // callB's write succeeds.
        await callB;

        // State must reflect callB's value -- callA's failure must not
        // clobber it even though callA started first.
        expect(container.read(focusTaskLabelProvider), equals('second'));
      },
    );

    test('a stored value round-trips through a fresh container', () async {
      SharedPreferences.setMockInitialValues({});
      final container1 = await makeContainer();
      addTearDown(container1.dispose);

      await container1
          .read(focusTaskLabelProvider.notifier)
          .set('Write Q3 report');

      // Simulate an app restart: read prefs back and build a fresh
      // container against the same underlying storage.
      final prefs = await SharedPreferences.getInstance();
      final container2 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container2.dispose);

      expect(container2.read(focusTaskLabelProvider), equals('Write Q3 report'));
    });
  });
}
