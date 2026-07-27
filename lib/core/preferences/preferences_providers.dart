import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/focus/timer_config.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden in main()');
});

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  ThemeMode build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final raw = prefs.getString(_key);
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> set(ThemeMode mode) async {
    final previous = state;
    state = mode;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(_key, mode.name);
    } catch (_) {
      state = previous;
      rethrow;
    }
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class LocaleNotifier extends Notifier<Locale?> {
  static const _key = 'locale';

  @override
  Locale? build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    return Locale(raw);
  }

  Future<void> set(Locale? locale) async {
    final previous = state;
    state = locale;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      if (locale == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, locale.languageCode);
      }
    } catch (_) {
      state = previous;
      rethrow;
    }
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale?>(LocaleNotifier.new);

class TimerConfigNotifier extends Notifier<TimerConfig> {
  static const _key = 'timer_config';

  @override
  TimerConfig build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const TimerConfig.defaults();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const TimerConfig.defaults();
      return TimerConfig.fromJson(decoded);
    } catch (_) {
      return const TimerConfig.defaults();
    }
  }

  Future<void> set(TimerConfig config) async {
    final previous = state;
    state = config;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(_key, jsonEncode(config.toJson()));
    } catch (_) {
      state = previous;
      rethrow;
    }
  }
}

final timerConfigProvider =
    NotifierProvider<TimerConfigNotifier, TimerConfig>(TimerConfigNotifier.new);

/// Holds the current per-session focus-task label and persists it locally.
///
/// The label is never `null`; an absent or empty stored value normalizes to
/// `''`, the canonical "no label" state.
class FocusTaskLabelNotifier extends Notifier<String> {
  static const _key = 'focus_task_label';

  /// Maximum label length in grapheme clusters.
  static const int maxLength = 80;

  /// Chains persistence writes so overlapping `set()` calls -- the focus-task
  /// field calls `set()` once per keystroke -- reach disk in call order.
  ///
  /// Without this, two `set()` calls in flight at once race their platform-
  /// channel writes, and whichever one's future happens to resolve last wins
  /// on disk, even if it was not the last-typed value. Each `set()` queues
  /// its write behind this future and replaces it with its own, so a write
  /// only starts once every earlier write has settled. A failed write is
  /// swallowed before being chained onward, so it reverts and rethrows only
  /// for its own caller and never blocks or fails a later call's write.
  Future<void> _writeChain = Future<void>.value();

  @override
  String build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final raw = prefs.getString(_key);
    if (raw == null) return '';
    return _normalize(raw);
  }

  /// Sets the label and persists it, chaining onto [_writeChain] so writes
  /// land in call order.
  ///
  /// Two `set()` calls can still be in flight at once, since each call
  /// updates [state] immediately but only awaits its own write. On failure,
  /// this only reverts [state] back to [previous] if [state] still equals
  /// this call's [normalized] value, i.e. no later call has since moved
  /// [state] on. Guarding the revert this way means a failed earlier write
  /// can never clobber the state a later, successful call already set. The
  /// error is always rethrown to the caller, regardless of the revert.
  Future<void> set(String raw) async {
    final previous = state;
    final normalized = _normalize(raw);
    state = normalized;

    final previousWrite = _writeChain;
    final thisWrite = previousWrite.catchError((_) {}).then((_) async {
      final prefs = ref.read(sharedPreferencesProvider);
      if (normalized.isEmpty) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, normalized);
      }
    });
    _writeChain = thisWrite.catchError((_) {});

    try {
      await thisWrite;
    } catch (_) {
      if (state == normalized) {
        state = previous;
      }
      rethrow;
    }
  }

  /// Trims surrounding whitespace and truncates to [maxLength] grapheme
  /// clusters, the same unit [LengthLimitingTextInputFormatter] uses, so the
  /// stored value can never disagree with the field and no surrogate pair is
  /// ever split.
  ///
  /// Trade-off: [LengthLimitingTextInputFormatter] caps the raw, untrimmed
  /// input at [maxLength] grapheme clusters, while this trims first and then
  /// takes [maxLength]. At the exact cap with trailing whitespace, the field
  /// can display [maxLength] characters while the stored value is shorter --
  /// an accepted consequence of the one-way controller/provider sync.
  static String _normalize(String raw) {
    final trimmed = raw.trim();
    return trimmed.characters.take(maxLength).toString();
  }
}

final focusTaskLabelProvider =
    NotifierProvider<FocusTaskLabelNotifier, String>(FocusTaskLabelNotifier.new);
