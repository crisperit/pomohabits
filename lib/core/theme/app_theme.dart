import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const _seed = Color(0xFFE53935);
const _radius = BorderRadius.all(Radius.circular(12));
const _topRadius = BorderRadius.vertical(top: Radius.circular(12));

// Pinned brand primary. fromSeed derives a washed-out primary at the
// extremes (pale salmon #ffb3ab in dark, muddy #904a43 in light) because it
// tunes tone to contrast math, not brand intent. D32F2F is the same red
// family as the seed (Material Red 700 vs the seed's Red 600) chosen so
// white-on-primary text/icons clear 4.5:1 in both themes while the fill
// itself still reads >=3:1 against both page backgrounds.
const _brandPrimary = Color(0xFFD32F2F);

// No dark-container overrides here (unlike _brandPrimary above): fromSeed's
// dark tonal ramp for this seed is already a proper warm-neutral M3 elevation
// scale (surface L*5.9 -> surfaceContainer L*11.9 -> ...High L*17.2 ->
// ...Highest L*21.9, ~5-6 L* points apart, all well within "clearly dark").
// A prior pass pinned these to hand-picked values, reasoning that 1.4.11's
// 3:1 non-text-contrast rule required each container tone to clear 3:1
// against the page `surface`. That is a misreading: 1.4.11 protects the
// boundary of a UI component that needs to be identified (e.g. a button
// edge, a focus ring), not every elevation tint in a dark theme - forcing
// 3:1 there is exactly what turns a dark surface ramp light grey. The actual
// "must not disappear" requirement (FilledButton, dialog) is met by the
// pinned red `_brandPrimary`, not by lightening these containers.

// Cool-green completion semantic, kept as a small fixed pair per theme
// rather than a second fromSeed run.
const _tertiaryLight = Color(0xFF2E7D32);
const _onTertiaryLight = Colors.white;
const _tertiaryContainerLight = Color(0xFFC8E6C9);
const _onTertiaryContainerLight = Color(0xFF1B3A1F);

const _tertiaryDark = Color(0xFF8BC98F);
const _onTertiaryDark = Color(0xFF0F2911);
const _tertiaryContainerDark = Color(0xFF25492A);
const _onTertiaryContainerDark = Color(0xFFC8E6C9);

const _dialogBarrierColor = Color(0x66000000);

class AppTheme {
  AppTheme._();

  static final ThemeData light = _build(
    ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.light,
    ).copyWith(
      primary: _brandPrimary,
      onPrimary: Colors.white,
      tertiary: _tertiaryLight,
      onTertiary: _onTertiaryLight,
      tertiaryContainer: _tertiaryContainerLight,
      onTertiaryContainer: _onTertiaryContainerLight,
    ),
  );

  static final ThemeData dark = _build(
    ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    ).copyWith(
      primary: _brandPrimary,
      onPrimary: Colors.white,
      tertiary: _tertiaryDark,
      onTertiary: _onTertiaryDark,
      tertiaryContainer: _tertiaryContainerDark,
      onTertiaryContainer: _onTertiaryContainerDark,
    ),
  );

  static ThemeData _build(ColorScheme colorScheme) {
    final base = ThemeData(useMaterial3: true, colorScheme: colorScheme);
    final interTextTheme = GoogleFonts.interTextTheme(base.textTheme);
    return base.copyWith(
      textTheme: interTextTheme.copyWith(
        // Countdown digits get a monospace display face: fixed glyph
        // advance widths mean tabular figures for free (no per-tick
        // jitter) and it gives the timer a distinct identity instead of
        // unmodified Inter everywhere (only new family added).
        displayLarge: GoogleFonts.jetBrainsMono(
          textStyle: interTextTheme.displayLarge,
        ),
        // Section-label token: labelLarge geometry (14/w500) plus wider
        // tracking so it reads as a header, not another row of body text.
        // Pair with colorScheme.onSurfaceVariant at the call site.
        labelLarge: interTextTheme.labelLarge?.copyWith(letterSpacing: 0.8),
        // headlineMedium (28) and bodySmall (12) already match the
        // page-hero / row-meta tokens the critique names; no override
        // needed for those two.
      ),
      appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
      cardTheme: const CardThemeData(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: _radius),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        border: UnderlineInputBorder(borderRadius: _topRadius),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: _radius),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainerHigh,
        elevation: 6,
        barrierColor: _dialogBarrierColor,
      ),
      // Styles the DropdownMenu popups in settings_dialog.dart (theme/locale)
      // and habit_form_page.dart (category/break-window): DropdownMenu reads
      // DropdownMenuTheme.of(context), not MenuTheme, so this is the entry
      // that actually reaches them (verified against the framework source,
      // package:flutter/src/material/dropdown_menu.dart). This is also what
      // fixes the near-invisible dark-mode popup (menu #2a1f1e on dialog
      // #241a19 pre-fix) by pinning it to surfaceContainerHighest, distinct
      // from the dialog's surfaceContainerHigh background.
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(
            colorScheme.surfaceContainerHighest,
          ),
        ),
      ),
    );
  }
}
