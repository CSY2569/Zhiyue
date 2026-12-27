import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/halo_input_border.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/theme/reading_theme.dart';

/// The 3px translucent focus halo painted around a focused input. A and B use
/// the shared Mist tints; warm and glass keep their own accent.
Color focusHalo(AppSkin skin, Brightness b, Color accent) {
  if (skin == AppSkin.warm || skin == AppSkin.glass) {
    return accent.withValues(alpha: 0.28);
  }
  return (b == Brightness.light
          ? const Color(0xFF93B4D4)
          : const Color(0xFF8FB6DF))
      .withValues(alpha: 0.28);
}

/// Application theme definitions (FEATURES 8.2 / 8.11).
///
/// [forSkin] builds the app-wide theme (one [AppSkin] × [Brightness]) and
/// attaches the reading palette independently of the skin, so the reader's
/// bitmap filters and page surfaces ride along while the chrome stays on the
/// skin's scheme. [light] and [dark] are the stock editorial entry points.
class AppTheme {
  AppTheme._();

  /// Stock light / dark themes: the editorial skin with the default paper /
  /// night reading palettes.
  static ThemeData light() => forSkin(AppSkin.editorial, Brightness.light,
      palette: ReadingPalette.paper);

  static ThemeData dark() => forSkin(AppSkin.editorial, Brightness.dark,
      palette: ReadingPalette.night);

  /// App themes built from a [AppSkin] × [Brightness]; the reading page palette
  /// rides along as a [ReadingPalette] extension (page rendering only).
  static ThemeData forSkin(
    AppSkin skin,
    Brightness brightness, {
    required ReadingPalette palette,
    bool glassEffects = true,
  }) {
    final t = SkinColors.of(skin, brightness);
    final spec = SkinSpec.of(skin, brightness, glassEffects: glassEffects);
    final glass = spec.glass;
    final titleToken = t.title;
    // Keep the pre-Mist accent as the seed. fromSeed derives secondaryContainer,
    // tertiaryContainer, onSurfaceVariant and other neutral roles from it; the
    // spec says only accent tokens change, so these roles must stay as they were.
    final seed = switch ((skin, brightness)) {
      (AppSkin.editorial, Brightness.light) => const Color(0xFFB23A2E),
      (AppSkin.editorial, Brightness.dark) => const Color(0xFFD2604F),
      (AppSkin.graphite, Brightness.light) => const Color(0xFFB8791F),
      (AppSkin.graphite, Brightness.dark) => const Color(0xFFE0A458),
      _ => t.accent, // warm keeps its own accent; C's palette is unchanged
    };
    final seeded = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final scheme = seeded.copyWith(
      primary: t.accent,
      onPrimary: t.onAccent,
      primaryContainer: t.accentContainer,
      onPrimaryContainer: t.onAccentContainer,
      secondary: t.secondary,
      onSecondary: t.onSecondary,
      error: t.error,
      surface: t.background,
      onSurface: t.text,
      surfaceContainerLowest: t.background,
      surfaceContainerLow: t.surface,
      surfaceContainer: t.surface,
      surfaceContainerHigh: t.surface,
      surfaceContainerHighest: t.card,
      outline: t.muted,
      outlineVariant: t.hairline,
    );

    final baseText = ThemeData(brightness: brightness, colorScheme: scheme)
        .textTheme
        .apply(bodyColor: t.text, displayColor: t.text);
    TextStyle? title(TextStyle? s) {
      if (s == null) return null;
      if (titleToken.applyToTextTheme) {
        return s.copyWith(
          fontFamily: titleToken.family,
          fontWeight: titleToken.themeWeight,
          letterSpacing: (s.letterSpacing ?? 0) + titleToken.themeLetterSpacing,
        );
      }
      return s.copyWith(fontWeight: s.fontWeight ?? titleToken.themeWeight);
    }
    // Graphite is the "tool" skin: its counts, progress and meta numbers use
    // tabular figures so digits do not jitter as they change.
    TextStyle? numeric(TextStyle? s) => skin == AppSkin.graphite
        ? s?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])
        : s;
    final textTheme = baseText.copyWith(
      displayLarge: title(baseText.displayLarge),
      displayMedium: title(baseText.displayMedium),
      displaySmall: title(baseText.displaySmall),
      headlineLarge: title(baseText.headlineLarge),
      headlineMedium: title(baseText.headlineMedium),
      headlineSmall: title(baseText.headlineSmall),
      titleLarge: title(baseText.titleLarge),
      titleMedium: titleToken.applyToTextTheme
          ? title(baseText.titleMedium)
          : baseText.titleMedium,
      titleSmall: titleToken.applyToTextTheme
          ? title(baseText.titleSmall)
          : baseText.titleSmall,
      bodyLarge: numeric(baseText.bodyLarge),
      labelMedium: numeric(baseText.labelMedium),
      labelSmall: numeric(baseText.labelSmall),
    );

    final radiusSmall = BorderRadius.circular(t.radiusSmall);
    final radiusMedium = BorderRadius.circular(t.radiusMedium);
    final radiusPanel = BorderRadius.circular(t.radiusPanel);
    final hoverAlpha = brightness == Brightness.light ? 0.07 : 0.09;
    final pressedAlpha = brightness == Brightness.light ? 0.12 : 0.15;
    final inputRadius = radiusMedium;
    final idleBorder = OutlineInputBorder(
      borderRadius: inputRadius,
      borderSide: BorderSide(color: t.hairline),
    );
    final errorBorder = OutlineInputBorder(
      borderRadius: inputRadius,
      borderSide: BorderSide(color: t.error),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      // Hover, press and keyboard-focus feedback are accent tints so every
      // skin's interaction state reads as part of its palette.
      hoverColor: t.accent.withValues(alpha: hoverAlpha),
      splashColor: t.accent.withValues(alpha: pressedAlpha),
      highlightColor: t.accent.withValues(alpha: pressedAlpha),
      focusColor: t.accent.withValues(alpha: 0.18),
      textTheme: textTheme,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      appBarTheme: AppBarTheme(
        backgroundColor: t.surface,
        foregroundColor: t.text,
        elevation: 0,
        centerTitle: true,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: glass?.shellFallbackFill ?? t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
            borderRadius: radiusPanel,
            side: BorderSide(color: glass?.shellBorder ?? t.hairline)),
        textStyle: TextStyle(color: t.text, fontSize: 14),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: glass?.shellFallbackFill ?? t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalBackgroundColor: glass?.shellFallbackFill ?? t.surface,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(t.radiusPanel))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: glass?.shellFallbackFill ?? t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius: radiusPanel,
            side: BorderSide(color: glass?.shellBorder ?? t.hairline)),
        titleTextStyle: title(baseText.titleLarge)?.copyWith(color: t.text),
        contentTextStyle: TextStyle(color: t.text, fontSize: 14, height: 1.5),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.text,
        contentTextStyle: TextStyle(color: t.background, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: radiusMedium),
        insetPadding: const EdgeInsets.symmetric(
            horizontal: Golden.s21, vertical: Golden.s13),
      ),
      dividerTheme:
          DividerThemeData(color: t.hairline, thickness: 1, space: Golden.s21),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
            color: t.text.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(t.radiusSmall)),
        textStyle: TextStyle(color: t.background, fontSize: 12),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: radiusSmall),
        side: BorderSide(color: t.hairline),
        backgroundColor: t.card,
        selectedColor: t.accentContainer,
        labelStyle: TextStyle(color: t.text, fontSize: 13),
        secondaryLabelStyle:
            TextStyle(color: t.onAccentContainer, fontSize: 13),
      ),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
        backgroundColor: t.accent,
        foregroundColor: t.onAccent,
        shape: const StadiumBorder(),
      )),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
        foregroundColor: t.text,
        side: BorderSide(color: t.hairline),
        shape: const StadiumBorder(),
      )),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
        foregroundColor: t.accent,
        shape: RoundedRectangleBorder(borderRadius: radiusMedium),
      )),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: glass?.shellFallbackFill ?? t.card,
        hintStyle: TextStyle(color: t.muted, fontSize: 13),
        labelStyle: TextStyle(color: t.muted),
        floatingLabelStyle: TextStyle(color: t.accent),
        border: idleBorder,
        enabledBorder: idleBorder,
        focusedBorder: HaloOutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: t.accent),
          haloColor: focusHalo(skin, brightness, t.accent),
        ),
        errorBorder: errorBorder,
        focusedErrorBorder: errorBorder,
        prefixIconConstraints:
            const BoxConstraints(minWidth: 40, minHeight: 32),
        suffixIconConstraints:
            const BoxConstraints(minWidth: 40, minHeight: 32),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: t.accent,
        inactiveTrackColor: t.accent.withValues(alpha: 0.18),
        thumbColor: t.accent,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
        visualDensity: const VisualDensity(vertical: -1),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radiusMedium),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: t.hairline)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? t.accentContainer
              : t.card,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? t.onAccentContainer
              : t.muted,
        ),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed)
              ? t.accent.withValues(alpha: pressedAlpha)
              : states.contains(WidgetState.hovered)
                  ? t.accent.withValues(alpha: hoverAlpha)
                  : null,
        ),
      )),
      extensions: [spec, palette],
      scaffoldBackgroundColor: skin == AppSkin.glass ? Colors.transparent : null,
    );
  }
}
