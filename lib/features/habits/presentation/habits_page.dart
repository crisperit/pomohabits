import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../data/habit.dart';
import '../../../data/habit_stat.dart';
import '../../../l10n/app_localizations.dart';
import '../../insights/insights_controller.dart';
import '../habits_controller.dart';

class HabitsPage extends ConsumerWidget {
  const HabitsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final habitsAsync = ref.watch(habitsListProvider);
    // Stats are a secondary, best-effort signal on this primary surface: a
    // loading or failing fetch degrades to showing no count rather than
    // blocking or breaking the habit list (the break flow depends on it).
    final statsAsync = ref.watch(insightsHabitStatsProvider);
    final statsByHabitId = statsAsync.maybeWhen(
      data: (stats) => {for (final s in stats) s.habitId: s},
      orElse: () => <String, HabitStat>{},
    );

    // Desktop affordance (P10): above the breakpoint the add action moves
    // into the AppBar as a labelled button; below it, the FAB remains the
    // mobile-appropriate affordance.
    final isDesktop = MediaQuery.sizeOf(context).width >= _desktopBreakpoint;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.habitsTitle),
        actions: [
          if (isDesktop)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: () => unawaited(context.push(routeAddHabit)),
                icon: const Icon(Icons.add),
                label: Text(l10n.addHabitButton),
              ),
            ),
          if (isDesktop)
            TextButton.icon(
              onPressed: () => ref.invalidate(habitsListProvider),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.habitsRefreshTooltip),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l10n.habitsRefreshTooltip,
              onPressed: () => ref.invalidate(habitsListProvider),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: habitsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(l10n.habitsLoadError)),
            data: (habits) {
              if (habits.isEmpty) {
                return Center(child: Text(l10n.habitsEmpty));
              }

              final alwaysShown = habits.where((h) => h.alwaysShown).toList();
              final randomized = habits.where((h) => !h.alwaysShown).toList();

              return ListView(
                children: [
                  if (alwaysShown.isNotEmpty) ...[
                    _SectionHeader(label: l10n.habitsGroupAlwaysShown),
                    for (final habit in alwaysShown)
                      _HabitTile(
                        habit: habit,
                        l10n: l10n,
                        stat: statsByHabitId[habit.id],
                      ),
                  ],
                  if (randomized.isNotEmpty) ...[
                    _SectionHeader(label: l10n.habitsGroupRandomized),
                    for (final habit in randomized)
                      _HabitTile(
                        habit: habit,
                        l10n: l10n,
                        stat: statsByHabitId[habit.id],
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
      floatingActionButton: isDesktop
          ? null
          : FloatingActionButton(
              onPressed: () => unawaited(context.push(routeAddHabit)),
              child: const Icon(Icons.add),
            ),
    );
  }
}

/// Width above which the add-habit action moves from a FAB into a labelled
/// AppBar button (P10 desktop affordance).
const _desktopBreakpoint = 700.0;

// ---------------------------------------------------------------------------
// Section header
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

// ---------------------------------------------------------------------------
// Habit tile with overflow menu
// ---------------------------------------------------------------------------

class _HabitTile extends ConsumerWidget {
  const _HabitTile({required this.habit, required this.l10n, this.stat});

  final Habit habit;
  final AppLocalizations l10n;

  /// Completion count/last-completed for this habit. Null while the stats
  /// fetch is loading or has failed -- in which case no count is shown.
  final HabitStat? stat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Row-meta token (P5): bodySmall + onSurfaceVariant, so the facet line
    // reads as secondary metadata rather than another body-text row.
    final metaStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    // Card treatment (theme's cardTheme: elevation 1, 12px radius) matches
    // the break screen's rounded-container language for habit rows -- see
    // implementation report for why this, rather than break_screen's own
    // widgets, is the reused reference.
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: habit.icon != null
            ? Text(
                habit.icon!,
                style: const TextStyle(fontSize: 24),
              )
            : habit.alwaysShown
                ? const Icon(Icons.push_pin)
                : const Icon(Icons.task_alt),
        title: Text(habit.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_categoryLabel(l10n, habit.category)} · '
              '${_breakWindowLabel(l10n, habit.applicableBreakWindow)}',
              style: metaStyle,
            ),
            if (stat != null && stat!.completionCount > 0)
              Text(
                l10n.insightsHabitCompletionCount(stat!.completionCount),
                style: metaStyle,
              ),
          ],
        ),
        onTap: () => unawaited(context.push(routeEditHabit, extra: habit)),
        trailing: PopupMenuButton<_HabitAction>(
          onSelected: (action) {
            switch (action) {
              case _HabitAction.edit:
                unawaited(context.push(routeEditHabit, extra: habit));
              case _HabitAction.delete:
                unawaited(_confirmDelete(context, ref));
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: _HabitAction.edit,
              child: Text(l10n.habitEditAction),
            ),
            PopupMenuItem(
              value: _HabitAction.delete,
              child: Text(l10n.habitDeleteAction),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(habitsControllerProvider.notifier);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.habitDeleteConfirmTitle),
        content: Text(l10n.habitDeleteConfirmBody(habit.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.habitDeleteConfirmCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.habitDeleteAction),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final deleted = await controller.deleteHabit(habit.id);
    if (deleted) {
      ref.invalidate(habitsListProvider);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.habitDeletedSuccess)),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.habitDeleteError)),
      );
    }
  }

  String _categoryLabel(AppLocalizations l10n, HabitCategory category) =>
      switch (category) {
        HabitCategory.oneTime => l10n.categoryOneTime,
        HabitCategory.daily => l10n.categoryDaily,
        HabitCategory.unlimited => l10n.categoryUnlimited,
      };

  String _breakWindowLabel(AppLocalizations l10n, HabitBreakWindow window) =>
      switch (window) {
        HabitBreakWindow.short => l10n.breakWindowShort,
        HabitBreakWindow.long => l10n.breakWindowLong,
        HabitBreakWindow.both => l10n.breakWindowBoth,
      };
}

enum _HabitAction { edit, delete }
