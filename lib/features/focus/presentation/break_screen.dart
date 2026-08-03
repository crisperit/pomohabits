import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/preferences/preferences_providers.dart';
import '../../../data/habit.dart';
import '../../../data/habits_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../../habits/habits_controller.dart';
import '../break_selection.dart';
import '../builtin_suggestions.dart';
import '../focus_session.dart';
import '../focus_session_controller.dart';

/// Font size of the spotlight habit's emoji/icon and the built-in
/// suggestion's icon -- shared so both states render the same skeleton.
const _heroLeadingSize = 96.0;

/// Full-screen break presentation shown while a Pomodoro break is active.
///
/// Content (always-shown habits, randomized pick, or built-in suggestion) is
/// computed once when habit data first becomes available and cached for the
/// lifetime of the widget. The break countdown ticks every second and rebuilds
/// this widget; the cached presentation prevents the random pick from
/// reshuffling on each tick.
///
/// One thing is always shown large and centered -- the "spotlight" pick (the
/// randomized draw, or the built-in suggestion when the randomized pool is
/// empty). Always-shown habits render as a quiet secondary row underneath
/// regardless of which one takes the spotlight; they are never equal-weight
/// with it and never promoted into it themselves.
class BreakScreen extends ConsumerStatefulWidget {
  const BreakScreen({required this.isLongBreak, super.key});

  /// Whether this is a long-break presentation (affects eligibility filtering).
  final bool isLongBreak;

  @override
  ConsumerState<BreakScreen> createState() => _BreakScreenState();
}

class _BreakScreenState extends ConsumerState<BreakScreen> {
  /// Single [Random] instance used for all randomization on this break.
  final Random _random = Random();

  /// Cached result of [selectBreakPresentation], computed once when data lands.
  BreakPresentation? _presentation;

  /// Cached built-in suggestion, computed once alongside [_presentation].
  BuiltInSuggestion? _builtInSuggestion;

  /// The randomized habit currently displayed, set by a Roll-again tap.
  ///
  /// `null` until the user taps Roll-again; at that point it holds the
  /// newly drawn habit and survives countdown-tick rebuilds. The displayed
  /// habit is `_rolledHabit ?? presentation.randomizedHabit`.
  Habit? _rolledHabit;

  /// Habit ids marked complete during this break (optimistic local state only).
  ///
  /// Completion is recorded server-side via [_markComplete]; this set tracks
  /// which tiles should render in their completed visual state for the
  /// remainder of the break. It does not affect the cached [_presentation].
  final Set<String> _completedHabitIds = {};

  /// Owns keyboard focus so the Escape shortcut below is reachable.
  ///
  /// `Focus(autofocus: true)` does not work here: [BreakScreen] mounts above
  /// the router (see `BreakPresenter`), so by the time a break starts the
  /// root `FocusScope` already has a focused child from the underlying route
  /// -- and autofocus only applies when a scope has none. Requesting focus
  /// explicitly steals it from whatever was focused underneath, which is
  /// exactly what a modal break surface should do.
  final FocusNode _focusNode = FocusNode(debugLabel: 'BreakScreen');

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

  /// Computes and caches [_presentation] and [_builtInSuggestion] from [habits].
  ///
  /// No-op if already cached -- guards against rebuilds triggered by the
  /// countdown ticker.
  void _ensurePresentationCached(List<Habit> habits) {
    if (_presentation != null) return;
    _presentation = selectBreakPresentation(
      habits: habits,
      isLongBreak: widget.isLongBreak,
      random: _random,
    );
    _builtInSuggestion = pickBuiltInSuggestion(_random);
  }

  /// Optimistically marks [habitId] complete and records the completion
  /// server-side.
  ///
  /// Double-tap guard: ignores the call if [habitId] is already in
  /// [_completedHabitIds]. On [PostgrestException] the optimistic state is
  /// reverted and a [SnackBar] surfaces the error.
  Future<void> _markComplete(String habitId) async {
    if (_completedHabitIds.contains(habitId)) return;
    setState(() => _completedHabitIds.add(habitId));
    try {
      await ref.read(habitsRepositoryProvider).completeHabit(habitId);
    } on PostgrestException {
      setState(() => _completedHabitIds.remove(habitId));
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.breakCompleteError)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(focusSessionControllerProvider);
    final habitsAsync = ref.watch(habitsListProvider);
    final focusTaskLabel = ref.watch(focusTaskLabelProvider);
    final colorScheme = Theme.of(context).colorScheme;

    final phaseLabel = widget.isLongBreak
        ? l10n.focusPhaseLongBreak
        : l10n.focusPhaseShortBreak;
    final countdown = formatRemaining(session.remaining);

    return PopScope(
      canPop: false,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            ref.read(focusSessionControllerProvider.notifier).endBreak();
          },
        },
        child: Focus(
          focusNode: _focusNode,
          child: Scaffold(
            // Distinct background register (surfaceContainerLowest, not the
            // work screen's plain surface) so the eye registers "different
            // mode" before reading anything.
            backgroundColor: colorScheme.surfaceContainerLowest,
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      phaseLabel,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    // Countdown demoted to quiet metadata: a break screen
                    // that makes you watch the clock defeats itself.
                    Text(
                      countdown,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    if (focusTaskLabel.isNotEmpty) ...[
                      Text(
                        l10n.breakBackTo(focusTaskLabel),
                        style: Theme.of(context).textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 24),
                    ],

                    // Content area -- one spotlight habit, centered. All
                    // three async states (data/loading/error) share this same
                    // skeleton so the layout never changes shape when data
                    // lands. LayoutBuilder + a minHeight constraint keeps it
                    // vertically centered when short and scrollable instead
                    // of overflowing when a long secondary list would not fit
                    // a small viewport.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 560),
                                child: habitsAsync.when(
                                  data: (habits) {
                                    _ensurePresentationCached(habits);
                                    return _buildContent(
                                      l10n,
                                      _presentation!,
                                      _builtInSuggestion!,
                                    );
                                  },
                                  loading: () {
                                    // Never-blank guarantee: show a built-in
                                    // suggestion while habits are loading.
                                    _builtInSuggestion ??=
                                        pickBuiltInSuggestion(_random);
                                    return _entrance(
                                      _SuggestionCard(
                                        label: l10n.breakSuggestionLabel,
                                        text: _suggestionText(
                                          l10n,
                                          _builtInSuggestion!,
                                        ),
                                      ),
                                    );
                                  },
                                  error: (e, st) {
                                    // Never-blank guarantee: show a built-in
                                    // suggestion when loading errored.
                                    _builtInSuggestion ??=
                                        pickBuiltInSuggestion(_random);
                                    return _entrance(
                                      _SuggestionCard(
                                        label: l10n.breakSuggestionLabel,
                                        text: _suggestionText(
                                          l10n,
                                          _builtInSuggestion!,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Dismiss action, demoted: a screen designed not to be
                    // dismissed should not put its biggest button here.
                    Center(
                      child: TextButton(
                        onPressed: () {
                          ref
                              .read(focusSessionControllerProvider.notifier)
                              .endBreak();
                        },
                        child: Text(l10n.breakEndButton),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        // Surfaces the CallbackShortcuts Escape binding above
                        // as a visible hint. Not localized via AppLocalizations:
                        // this pass is scoped to break_screen.dart and cannot
                        // add an ARB entry (see implementation report).
                        'or press Esc',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                      ),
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

  Widget _buildContent(
    AppLocalizations l10n,
    BreakPresentation presentation,
    BuiltInSuggestion suggestion,
  ) {
    // FR-011: the built-in suggestion takes the spotlight whenever the
    // randomized pool is empty (BreakPresentation.useBuiltInSuggestion) --
    // always-shown habits still render, but only as the secondary row. They
    // are never promoted into the spotlight themselves.
    if (presentation.useBuiltInSuggestion) {
      return _entrance(
        _buildSpotlight(
          l10n,
          spotlightContent: _SuggestionCard(
            label: l10n.breakSuggestionLabel,
            text: _suggestionText(l10n, suggestion),
          ),
          secondaryHabits: presentation.alwaysShownHabits,
          rollAgain: null,
        ),
      );
    }

    // Randomized pool non-empty -- it always takes the spotlight.
    final spotlightPick = _rolledHabit ?? presentation.randomizedHabit!;
    return _entrance(
      _buildSpotlight(
        l10n,
        spotlightContent: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SectionLabel(label: l10n.breakRandomLabel),
            _SpotlightHabitCard(
              habit: spotlightPick,
              isCompleted: _completedHabitIds.contains(spotlightPick.id),
              onComplete: () => _markComplete(spotlightPick.id),
            ),
          ],
        ),
        secondaryHabits: presentation.alwaysShownHabits,
        rollAgain: TextButton.icon(
          onPressed: presentation.eligibleRandomPool.length >= 2
              ? () {
                  setState(() {
                    _rolledHabit = rollRandomizedHabit(
                      pool: presentation.eligibleRandomPool,
                      current: spotlightPick,
                      random: _random,
                    );
                  });
                }
              : null,
          icon: const Icon(Icons.shuffle),
          label: Text(l10n.breakRollAgain),
        ),
      ),
    );
  }

  /// Builds the spotlight slot ([spotlightContent] -- either a habit card or
  /// the built-in suggestion card), its optional Roll-again control, and the
  /// quiet secondary row of any always-shown habits.
  Widget _buildSpotlight(
    AppLocalizations l10n, {
    required Widget spotlightContent,
    required List<Habit> secondaryHabits,
    required Widget? rollAgain,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        spotlightContent,
        if (rollAgain != null) ...[
          const SizedBox(height: 8),
          rollAgain,
        ],
        if (secondaryHabits.isNotEmpty) ...[
          const SizedBox(height: 24),
          _SectionLabel(label: l10n.breakAlwaysShownLabel),
          ...secondaryHabits.map(
            (habit) => _SecondaryHabitRow(
              habit: habit,
              isCompleted: _completedHabitIds.contains(habit.id),
              onComplete: () => _markComplete(habit.id),
            ),
          ),
        ],
      ],
    );
  }

  /// Wraps [child] in the single entrance animation: fade + rise ~24px over
  /// ~400ms. This is the only animation that plays when break content first
  /// appears -- not staggered per row -- and it does not replay on
  /// countdown-tick rebuilds or a Roll-again tap, because this widget stays
  /// at the same tree slot across those rebuilds.
  Widget _entrance(Widget child) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 24),
          child: child,
        ),
      ),
      child: child,
    );
  }

  String _suggestionText(AppLocalizations l10n, BuiltInSuggestion suggestion) =>
      switch (suggestion) {
        BuiltInSuggestion.stretch => l10n.breakSuggestionStretch,
        BuiltInSuggestion.hydrate => l10n.breakSuggestionHydrate,
        BuiltInSuggestion.lookAway => l10n.breakSuggestionLookAway,
        BuiltInSuggestion.breathe => l10n.breakSuggestionBreathe,
        BuiltInSuggestion.walk => l10n.breakSuggestionWalk,
      };
}

// ---------------------------------------------------------------------------
// Private sub-widgets
// ---------------------------------------------------------------------------

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// The single large "spotlight" habit: a big emoji/icon, its name at a
/// display token, and the mark-complete control.
///
/// Completion reads as colour + motion (an [AnimatedContainer] tint to
/// [ColorScheme.tertiaryContainer] plus an [AnimatedScale] pop) instead of a
/// static strikethrough.
class _SpotlightHabitCard extends StatelessWidget {
  const _SpotlightHabitCard({
    required this.habit,
    required this.isCompleted,
    required this.onComplete,
  });

  final Habit habit;
  final bool isCompleted;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          decoration: BoxDecoration(
            color: isCompleted ? colorScheme.tertiaryContainer : null,
            borderRadius: const BorderRadius.all(Radius.circular(24)),
          ),
          child: AnimatedScale(
            scale: isCompleted ? 1.03 : 1.0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                habit.icon != null
                    ? Text(
                        habit.icon!,
                        style: const TextStyle(fontSize: _heroLeadingSize),
                      )
                    : Icon(
                        habit.alwaysShown ? Icons.push_pin : Icons.task_alt,
                        size: _heroLeadingSize,
                        color: isCompleted
                            ? colorScheme.onTertiaryContainer
                            : colorScheme.onSurfaceVariant,
                      ),
                const SizedBox(height: 16),
                Text(
                  habit.name,
                  style: textTheme.displaySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        IconButton(
          onPressed: isCompleted ? null : onComplete,
          tooltip: l10n.breakMarkComplete,
          iconSize: 32,
          icon: Icon(
            isCompleted ? Icons.check_circle : Icons.check_circle_outline,
            color: isCompleted ? colorScheme.tertiary : null,
          ),
        ),
      ],
    );
  }
}

/// A quiet, compact row for an always-shown habit that is not the spotlight.
///
/// Deliberately smaller and less decorated than [_SpotlightHabitCard] -- it
/// is a secondary aside, not an equal-weight tile.
class _SecondaryHabitRow extends StatelessWidget {
  const _SecondaryHabitRow({
    required this.habit,
    required this.isCompleted,
    required this.onComplete,
  });

  final Habit habit;
  final bool isCompleted;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isCompleted ? colorScheme.tertiaryContainer : null,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Row(
        children: [
          habit.icon != null
              ? Text(habit.icon!, style: const TextStyle(fontSize: 20))
              : Icon(
                  habit.alwaysShown ? Icons.push_pin : Icons.task_alt,
                  size: 20,
                  color: colorScheme.onSurfaceVariant,
                ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              habit.name,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          IconButton(
            onPressed: isCompleted ? null : onComplete,
            tooltip: l10n.breakMarkComplete,
            icon: Icon(
              isCompleted ? Icons.check_circle : Icons.check_circle_outline,
              color: isCompleted ? colorScheme.tertiary : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Built-in suggestion card (never-blank fallback).
///
/// Shares the same centered skeleton as [_SpotlightHabitCard] so the
/// loading/error/empty-pool states never change layout shape when real habit
/// data lands.
class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SectionLabel(label: label),
        Icon(
          Icons.self_improvement,
          size: _heroLeadingSize,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(
          text,
          style: Theme.of(context).textTheme.displaySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
