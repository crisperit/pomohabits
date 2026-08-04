import '../../l10n/app_localizations.dart';

/// Formats [d] as a localized, hours-aware duration ("25 min", "5 h 12 min")
/// for aggregate totals (a session group's total elapsed time, the summary
/// strip's today/7-day totals).
///
/// Unlike `formatRemaining` in `focus/focus_session.dart` -- a countdown
/// formatter for a single running Pomodoro, clamped at 99:59 -- this never
/// caps, since aggregate totals routinely exceed that range. Truncates to
/// whole minutes above one minute. A duration under a minute (but not
/// exactly zero) renders in seconds instead, so a genuine recorded session
/// doesn't read as "0 min" next to a non-zero session count. Requires
/// [AppLocalizations] rather than being a pure top-level function, since
/// "h" / "min" / "s" vs "godz." / "min" / "s" are localized unit strings,
/// not just number formatting.
String formatAggregateDuration(Duration d, AppLocalizations l10n) {
  if (d == Duration.zero) {
    return l10n.insightsDurationMinutes(0);
  }
  if (d.inSeconds < 60) {
    return l10n.insightsDurationSeconds(d.inSeconds);
  }
  final totalMinutes = d.inMinutes;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) {
    return l10n.insightsDurationMinutes(minutes);
  }
  return l10n.insightsDurationHoursMinutes(hours, minutes);
}
