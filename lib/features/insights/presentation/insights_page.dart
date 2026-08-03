import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../data/focus_session_record.dart';
import '../../../data/habit.dart';
import '../../../data/habit_stat.dart';
import '../../../features/focus/focus_session.dart' show formatRemaining;
import '../../../l10n/app_localizations.dart';
import '../../habits/habits_controller.dart';
import '../insights_controller.dart';

/// Read-only surface for FR-020 (focus-session history) and FR-022
/// (per-habit completion frequency). Nothing here mutates, deletes, or
/// re-runs anything.
class InsightsPage extends ConsumerWidget {
  const InsightsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).toString();
    final sessionsAsync = ref.watch(insightsSessionsProvider);
    final habitsAsync = ref.watch(habitsListProvider);
    final statsAsync = ref.watch(insightsHabitStatsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.insightsTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(insightsSessionsProvider);
              ref.invalidate(insightsHabitStatsProvider);
              ref.invalidate(habitsListProvider);
              await Future.wait([
                ref.read(insightsSessionsProvider.future),
                ref.read(insightsHabitStatsProvider.future),
                ref.read(habitsListProvider.future),
              ]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                _SectionHeader(label: l10n.insightsSessionsSectionTitle),
                ..._buildSessionsSection(l10n, sessionsAsync, locale),
                _SectionHeader(label: l10n.insightsHabitsSectionTitle),
                ..._buildHabitsSection(l10n, habitsAsync, statsAsync, locale),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSessionsSection(
    AppLocalizations l10n,
    AsyncValue<List<FocusSessionRecord>> sessionsAsync,
    String locale,
  ) {
    return sessionsAsync.when(
      loading: () => const [_SectionLoading()],
      error: (_, _) => [_SectionMessage(text: l10n.insightsSessionsLoadError)],
      data: (sessions) {
        if (sessions.isEmpty) {
          return [_SectionMessage(text: l10n.insightsSessionsEmpty)];
        }
        return [
          for (final session in sessions)
            _SessionTile(session: session, l10n: l10n, locale: locale),
        ];
      },
    );
  }

  List<Widget> _buildHabitsSection(
    AppLocalizations l10n,
    AsyncValue<List<Habit>> habitsAsync,
    AsyncValue<List<HabitStat>> statsAsync,
    String locale,
  ) {
    return habitsAsync.when(
      loading: () => const [_SectionLoading()],
      error: (_, _) => [_SectionMessage(text: l10n.insightsHabitsLoadError)],
      data: (habits) {
        if (habits.isEmpty) {
          return [_SectionMessage(text: l10n.insightsHabitsEmpty)];
        }
        // A failed or still-loading stats fetch degrades to an empty map, so
        // every habit falls back to the never-completed display below rather
        // than blocking the (primary) habit list from rendering.
        final statsByHabitId = statsAsync.maybeWhen(
          data: (stats) => {for (final s in stats) s.habitId: s},
          orElse: () => <String, HabitStat>{},
        );
        return [
          for (final habit in habits)
            _HabitStatTile(
              habit: habit,
              stat: statsByHabitId[habit.id],
              l10n: l10n,
              locale: locale,
            ),
        ];
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Section scaffolding
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SectionLoading extends StatelessWidget {
  const _SectionLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _SectionMessage extends StatelessWidget {
  const _SectionMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(child: Text(text)),
    );
  }
}

// ---------------------------------------------------------------------------
// Session row
// ---------------------------------------------------------------------------

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.l10n,
    required this.locale,
  });

  final FocusSessionRecord session;
  final AppLocalizations l10n;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final label = session.focusTaskLabel;
    final formattedStart =
        DateFormat.yMd(locale).add_Hm().format(session.startedAt.toLocal());

    // P6: the task label is the meaningful identifier for a session, so it
    // takes the title slot; the timestamp demotes to metadata. Sessions with
    // no label fall back to the timestamp as the title.
    return ListTile(
      leading: Icon(
        session.completed ? Icons.check_circle : Icons.timelapse,
      ),
      title: Text(
        label != null ? l10n.insightsSessionTaskLabel(label) : formattedStart,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) Text(formattedStart),
          Text(formatRemaining(session.elapsed)),
        ],
      ),
      trailing: _StatusPill(
        label: session.completed
            ? l10n.insightsSessionCompleted
            : l10n.insightsSessionEndedEarly,
        completed: session.completed,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Status pill (P7)
// ---------------------------------------------------------------------------

/// Small filled pill for a session's completion status, using the
/// secondary/error container roles instead of a bare trailing [Text].
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.completed});

  final String label;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: completed
            ? colorScheme.secondaryContainer
            : colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: completed
                  ? colorScheme.onSecondaryContainer
                  : colorScheme.onErrorContainer,
            ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Habit stat row
// ---------------------------------------------------------------------------

class _HabitStatTile extends StatelessWidget {
  const _HabitStatTile({
    required this.habit,
    required this.stat,
    required this.l10n,
    required this.locale,
  });

  final Habit habit;
  final HabitStat? stat;
  final AppLocalizations l10n;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final count = stat?.completionCount ?? 0;
    final lastCompletedAt = stat?.lastCompletedAt;
    final lastCompletedText = lastCompletedAt == null
        ? l10n.insightsHabitNeverCompleted
        : l10n.insightsHabitLastCompleted(
            DateFormat.yMd(locale).format(lastCompletedAt.toLocal()),
          );

    return ListTile(
      leading: habit.icon != null
          ? Text(habit.icon!, style: const TextStyle(fontSize: 24))
          : const Icon(Icons.task_alt),
      title: Text(habit.name),
      subtitle: Text(lastCompletedText),
      // Drop-zero-counts rule (matches habits_page's _HabitTile): "Completed:
      // 0" is noise, not signal, so a never-completed habit shows nothing
      // here rather than repeating what lastCompletedText already says.
      trailing:
          count > 0 ? Text(l10n.insightsHabitCompletionCount(count)) : null,
    );
  }
}
