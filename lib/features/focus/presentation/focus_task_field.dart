import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/preferences/preferences_providers.dart';
import '../../../l10n/app_localizations.dart';

/// Editable single-line field for the per-session focus-task label.
///
/// Seeds its [TextEditingController] from [focusTaskLabelProvider] once in
/// [initState] and never writes provider state back into the controller:
/// echoing the trimmed provider value back would eat a space the moment the
/// user types one and would fight the cursor position. Every keystroke pushes
/// straight to [FocusTaskLabelNotifier.set] via [_persist], which persists
/// immediately and surfaces a write failure with a resync and a SnackBar.
///
/// Shared between [HomePage]'s idle layout and [FocusTimerView] (the running
/// timer body it also renders) so the task can be typed from either state.
class FocusTaskField extends ConsumerStatefulWidget {
  const FocusTaskField({super.key});

  @override
  ConsumerState<FocusTaskField> createState() => _FocusTaskFieldState();
}

class _FocusTaskFieldState extends ConsumerState<FocusTaskField> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(focusTaskLabelProvider);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Persists [value] via [FocusTaskLabelNotifier.set], awaited so a write
  /// failure can be surfaced instead of becoming an unhandled async error.
  ///
  /// On failure, guards on [mounted] first, before touching [_controller] or
  /// [context]. This differs from the order in `break_screen.dart`'s
  /// `_markComplete`, which reverts local state before its [mounted] guard
  /// because that revert is still safe after disposal: here the revert
  /// mutates a [TextEditingController] that may already be disposed, so the
  /// guard must come first. Once [mounted] is confirmed, resyncs the
  /// controller text to the (reverted) provider value and shows a SnackBar.
  Future<void> _persist(String value) async {
    try {
      await ref.read(focusTaskLabelProvider.notifier).set(value);
    } catch (_) {
      if (!mounted) return;
      final reverted = ref.read(focusTaskLabelProvider);
      setState(() {
        _controller.value = TextEditingValue(
          text: reverted,
          selection: TextSelection.collapsed(offset: reverted.length),
        );
      });
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.focusTaskSaveError)));
    }
  }

  void _onChanged(String value) {
    unawaited(_persist(value));
    setState(() {});
  }

  void _clear() {
    _controller.clear();
    unawaited(_persist(''));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: TextField(
        key: const ValueKey('focusTaskField'),
        controller: _controller,
        decoration: InputDecoration(
          labelText: l10n.focusTaskLabelHint,
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: l10n.focusTaskClearTooltip,
                  onPressed: _clear,
                ),
        ),
        inputFormatters: [
          LengthLimitingTextInputFormatter(FocusTaskLabelNotifier.maxLength),
        ],
        onChanged: _onChanged,
      ),
    );
  }
}
