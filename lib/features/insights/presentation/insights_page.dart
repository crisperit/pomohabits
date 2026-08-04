import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../data/focus_session_record.dart';
import '../../../data/habit.dart';
import '../../../data/habit_stat.dart';
import '../../../features/focus/focus_session.dart' show formatRemaining;
import '../../../l10n/app_localizations.dart';
import '../../habits/habits_controller.dart';
import '../aggregate_duration.dart';
import '../insights_controller.dart';
import '../session_grouping.dart';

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
    final range = ref.watch(insightsRangeProvider);
    // Single instant shared by the summary and the filtered list so both
    // agree on what "now" means for this build.
    final now = DateTime.now();

    Future<void> onRefresh() async {
      ref.invalidate(insightsSessionsProvider);
      ref.invalidate(insightsHabitStatsProvider);
      ref.invalidate(habitsListProvider);
      await Future.wait([
        ref.read(insightsSessionsProvider.future),
        ref.read(insightsHabitStatsProvider.future),
        ref.read(habitsListProvider.future),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.insightsTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: DefaultTabController(
            length: 2,
            child: Column(
              children: [
                _SummaryStrip(
                  sessionsAsync: sessionsAsync,
                  l10n: l10n,
                  range: range,
                  now: now,
                  onRangeChanged: (next) =>
                      ref.read(insightsRangeProvider.notifier).select(next),
                ),
                TabBar(
                  tabs: [
                    Tab(text: l10n.insightsSessionsSectionTitle),
                    Tab(text: l10n.insightsHabitsSectionTitle),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      RefreshIndicator(
                        onRefresh: onRefresh,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: _buildSessionsSection(
                            l10n,
                            sessionsAsync,
                            locale,
                            range,
                            now,
                          ),
                        ),
                      ),
                      RefreshIndicator(
                        onRefresh: onRefresh,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: _buildHabitsSection(
                            l10n,
                            habitsAsync,
                            statsAsync,
                            locale,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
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
    InsightsRange range,
    DateTime now,
  ) {
    return sessionsAsync.when(
      loading: () => const [_SectionLoading()],
      error: (_, _) => [_SectionMessage(text: l10n.insightsSessionsLoadError)],
      data: (sessions) {
        if (sessions.isEmpty) {
          return [_SectionMessage(text: l10n.insightsSessionsEmpty)];
        }
        // The range filter narrows what's grouped/displayed, but the ceiling
        // gate below must stay about the FETCHED set (capped at 100, see
        // insightsSessionsProvider) -- not the filtered/displayed one -- so
        // it checks the unfiltered `sessions`, not `filtered`.
        final filtered = filterSessionsByRange(sessions, range, now: now);
        if (filtered.isEmpty) {
          return [_SectionMessage(text: l10n.insightsSessionsEmptyInRange)];
        }
        final groups = groupSessionsByLabel(filtered);
        return [
          // Only true once the fetch limit (100, see insightsSessionsProvider)
          // is actually in play -- otherwise this is a false claim.
          if (sessions.length >= 100)
            _CeilingNote(text: l10n.insightsSessionsCeilingNote),
          for (final group in groups)
            _SessionGroupTile(
              // Keyed by label (not list position) so ExpansionTile's
              // internal expanded state follows the group across a
              // recency-sort reorder instead of sticking to an index.
              key: ValueKey<String?>(group.label),
              group: group,
              l10n: l10n,
              locale: locale,
            ),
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
// Summary strip
// ---------------------------------------------------------------------------

/// Compact range selector + single-range summary shown above the tabs, so
/// it stays visible regardless of which tab is active. Hides itself while
/// sessions are loading or failed to load -- that state is already
/// surfaced inside the sessions tab.
///
/// [range] also drives the filtered session list below it (the sessions tab
/// re-filters by the same [range] and [now]), so picking "Today" here
/// updates both the numbers and the visible groups together.
class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.sessionsAsync,
    required this.l10n,
    required this.range,
    required this.now,
    required this.onRangeChanged,
  });

  final AsyncValue<List<FocusSessionRecord>> sessionsAsync;
  final AppLocalizations l10n;
  final InsightsRange range;
  final DateTime now;
  final ValueChanged<InsightsRange> onRangeChanged;

  @override
  Widget build(BuildContext context) {
    final sessions = sessionsAsync.value;
    if (sessions == null) return const SizedBox.shrink();

    final summary = computeSessionSummary(sessions, range: range, now: now);
    final theme = Theme.of(context);

    final segmentedButton = SegmentedButton<InsightsRange>(
      segments: [
        ButtonSegment(
          value: InsightsRange.today,
          label: Text(l10n.insightsRangeTodayLabel),
        ),
        ButtonSegment(
          value: InsightsRange.last7Days,
          label: Text(l10n.insightsRangeLast7DaysLabel),
        ),
        ButtonSegment(
          value: InsightsRange.last30Days,
          label: Text(l10n.insightsRangeLast30DaysLabel),
        ),
        ButtonSegment(
          value: InsightsRange.allTime,
          label: Text(l10n.insightsRangeAllTimeLabel),
        ),
      ],
      selected: {range},
      onSelectionChanged: (selection) => onRangeChanged(selection.first),
    );
    final totalsText = Text(
      '${l10n.insightsSummaryTime(formatAggregateDuration(summary.totalElapsed, l10n))} '
      '· ${l10n.insightsSummarySessions(summary.sessionCount)}',
      textAlign: TextAlign.end,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The 4-segment SegmentedButton lays out at its natural width
          // regardless of the row's available space (Flex gives flex==0
          // children unbounded constraints), so below this width it leaves
          // the totals text too little room to show anything but an
          // ellipsis -- see the app's 480px minimum window width in
          // main.dart. Stack instead of squeezing.
          if (constraints.maxWidth < _summaryStackBreakpoint) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                segmentedButton,
                const SizedBox(height: 8),
                totalsText,
              ],
            );
          }
          return Row(
            children: [
              segmentedButton,
              const SizedBox(width: 12),
              Expanded(child: totalsText),
            ],
          );
        },
      ),
    );
  }
}

/// Below this available width, the summary strip stacks the range selector
/// above the totals instead of sharing a row (see [_SummaryStrip.build]).
const _summaryStackBreakpoint = 500.0;

// ---------------------------------------------------------------------------
// Section scaffolding
// ---------------------------------------------------------------------------

class _CeilingNote extends StatelessWidget {
  const _CeilingNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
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
// Session group row
// ---------------------------------------------------------------------------

/// Collapsed shows the group's aggregate (label, total time, session count,
/// completed count, most recent session); expanded reveals the individual
/// sessions via the unchanged [_SessionTile].
class _SessionGroupTile extends StatelessWidget {
  const _SessionGroupTile({
    super.key,
    required this.group,
    required this.l10n,
    required this.locale,
  });

  final SessionGroup group;
  final AppLocalizations l10n;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final formattedLastSession = DateFormat.yMd(
      locale,
    ).add_Hm().format(group.mostRecentStartedAt.toLocal());

    // Collapsed into one metadata line (was four stacked Text widgets) --
    // time, session count, completed count, then a bare last-session
    // timestamp, joined with a locale-neutral separator.
    final metaLine =
        '${l10n.insightsSummaryTime(formatAggregateDuration(group.totalElapsed, l10n))} '
        '· ${l10n.insightsSummarySessions(group.sessionCount)} '
        '· ${l10n.insightsSessionGroupCompletedCount(group.completedCount)} '
        '· $formattedLastSession';

    // Card treatment (theme's cardTheme: elevation 1, 12px radius) matches
    // the break screen's rounded-container language -- see habits_page's
    // _HabitTile and the implementation report for why.
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(group.label ?? l10n.insightsSessionsNoLabelGroup),
        subtitle: Text(metaLine),
        children: [
          for (final session in group.sessions)
            _SessionTile(session: session, l10n: l10n, locale: locale),
        ],
      ),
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
    final formattedStart = DateFormat.yMd(
      locale,
    ).add_Hm().format(session.startedAt.toLocal());

    // P6: the task label is the meaningful identifier for a session, so it
    // takes the title slot; the timestamp demotes to metadata. Sessions with
    // no label fall back to the timestamp as the title.
    // Card treatment (theme's cardTheme: elevation 1, 12px radius) matches
    // the break screen's rounded-container language -- see habits_page's
    // _HabitTile and the implementation report for why.
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(session.completed ? Icons.check_circle : Icons.timelapse),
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

    // Card treatment (theme's cardTheme: elevation 1, 12px radius) matches
    // the break screen's rounded-container language -- see habits_page's
    // _HabitTile and the implementation report for why.
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: habit.icon != null
            ? Text(habit.icon!, style: const TextStyle(fontSize: 24))
            : const Icon(Icons.task_alt),
        title: Text(habit.name),
        subtitle: Text(lastCompletedText),
        // Drop-zero-counts rule (matches habits_page's _HabitTile):
        // "Completed: 0" is noise, not signal, so a never-completed habit
        // shows nothing here rather than repeating what lastCompletedText
        // already says.
        trailing: count > 0
            ? Text(l10n.insightsHabitCompletionCount(count))
            : null,
      ),
    );
  }
}
