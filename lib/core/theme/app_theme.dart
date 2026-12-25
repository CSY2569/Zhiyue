import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/theme/reading_theme.dart';

/// Application theme definitions (FEATURES 8.2 / 8.11).
///
/// Material 3 light + dark schemes. The seed color is a calm reading-friendly
/// teal; both schemes are generated from it. The reader route additionally
/// overrides the scheme per reading theme via [forReadingTheme] -- canvas /
/// card / text colors then come from the active [ReadingPalette], which is
/// attached as a theme extension so widgets can reach the bitmap filters.
///
/// [forSkin] builds the skin-based theme (one [AppSkin] × [Brightness]) and
/// attaches the reading palette independently of the skin. [light], [dark]
/// and [forReadingTheme] stay as the legacy reading-theme entry points until
/// the app switches to the skin wiring.
class AppTheme {
  AppTheme._();

  static const _seed = Color(0xFF2E6F6A);

  /// Stock light / dark themes. The reading palettes already encode the
  /// app's paper / night colors, so these delegate to [forReadingTheme]
  /// instead of building a second scheme by hand.
  static ThemeData light() => forReadingTheme(ReadingTheme.paper);

  static ThemeData dark() => forReadingTheme(ReadingTheme.night);

  /// App themes built from a [AppSkin] × [Brightness]; the reading page palette
  /// rides along as a [ReadingPalette] extension (page rendering only).
  static ThemeData forSkin(
    AppSkin skin,
    Brightness brightness, {
    required ReadingPalette palette,
  }) {
    final t = SkinColors.of(skin, brightness);
    final spec = SkinSpec.of(skin, brightness);
    final seeded =
        ColorScheme.fromSeed(seedColor: t.accent, brightness: brightness);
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
    TextStyle? title(TextStyle? s) => s?.copyWith(
          fontFamily: t.serifTitles ? 'ZhiYueSerif' : null,
          fontWeight: t.serifTitles
              ? FontWeight.w700
              : (s.fontWeight ?? FontWeight.w600),
          letterSpacing:
              t.serifTitles ? (s.letterSpacing ?? 0) + 0.6 : s.letterSpacing,
        );
    final textTheme = baseText.copyWith(
      displayLarge: title(baseText.displayLarge),
      displayMedium: title(baseText.displayMedium),
      displaySmall: title(baseText.displaySmall),
      headlineLarge: title(baseText.headlineLarge),
      headlineMedium: title(baseText.headlineMedium),
      headlineSmall: title(baseText.headlineSmall),
      titleLarge: title(baseText.titleLarge),
      bodyLarge: baseText.bodyLarge?.copyWith(
          fontFeatures: skin == AppSkin.graphite
              ? const [FontFeature.tabularFigures()]
              : null),
    );

    final radiusSmall = BorderRadius.circular(t.radiusSmall);
    final radiusMedium = BorderRadius.circular(t.radiusMedium);
    final radiusPanel = BorderRadius.circular(t.radiusPanel);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      appBarTheme: AppBarTheme(
        backgroundColor: t.surface,
        foregroundColor: t.text,
        elevation: 0,
        centerTitle: true,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
            borderRadius: radiusPanel, side: BorderSide(color: t.hairline)),
        textStyle: TextStyle(color: t.text, fontSize: 14),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalBackgroundColor: t.surface,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(t.radiusPanel))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius: radiusPanel, side: BorderSide(color: t.hairline)),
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
        shape: skin == AppSkin.warm
            ? const StadiumBorder()
            : RoundedRectangleBorder(borderRadius: radiusSmall),
        side: skin == AppSkin.graphite
            ? BorderSide(color: t.hairline)
            : BorderSide.none,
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
        shape: skin == AppSkin.graphite
            ? RoundedRectangleBorder(borderRadius: radiusMedium)
            : const StadiumBorder(),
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
        filled: skin == AppSkin.warm,
        fillColor: skin == AppSkin.warm ? t.card : null,
        hintStyle: TextStyle(color: t.muted, fontSize: 13),
        border: skin == AppSkin.editorial
            ? const UnderlineInputBorder(borderSide: BorderSide.none)
            : OutlineInputBorder(
                borderRadius: radiusMedium,
                borderSide: BorderSide(color: t.hairline)),
        enabledBorder: skin == AppSkin.editorial
            ? UnderlineInputBorder(borderSide: BorderSide(color: t.hairline))
            : OutlineInputBorder(
                borderRadius: radiusMedium,
                borderSide: BorderSide(color: t.hairline)),
        focusedBorder: skin == AppSkin.editorial
            ? UnderlineInputBorder(borderSide: BorderSide(color: t.accent))
            : OutlineInputBorder(
                borderRadius: radiusMedium,
                borderSide: BorderSide(color: t.accent)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: t.accent,
        inactiveTrackColor: t.accent.withValues(alpha: 0.18),
        thumbColor: t.accent,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          skin == AppSkin.graphite
              ? RoundedRectangleBorder(borderRadius: radiusMedium)
              : const StadiumBorder(),
        ),
      )),
      extensions: [spec, palette],
    );
  }

  /// Theme for the reader route under [theme] (FEATURES 8.11): scaffold
  /// background becomes the palette canvas, cards / placeholders take the
  /// palette surfaces, and the palette itself rides along as an extension.
  static ThemeData forReadingTheme(ReadingTheme theme) {
    final palette = readingPaletteFor(theme);
    final seeded = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: palette.brightness,
    );
    final scheme = seeded.copyWith(
      surface: palette.canvas,
      onSurface: palette.primaryText,
      surfaceContainerLow: palette.pageCard,
      surfaceContainerHighest: palette.placeholder,
    );
    return _base(scheme).copyWith(extensions: [palette]);
  }

  static ThemeData _base(ColorScheme scheme) {
    // Overlay surfaces across the app use the panel radius and the panel fill
    // so menus / sheets / dialogs read as the same material as the library's
    // floating panels (see `core/widgets/app_overlay.dart`).
    final radius = BorderRadius.circular(Golden.radiusPanel);
    final overlay = scheme.surfaceContainerLow;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: true,
      ),
      // Popup menus (view mode, annotation actions): rounded panel, no hard
      // shadow ring, serif-free but roomy rows.
      popupMenuTheme: PopupMenuThemeData(
        color: overlay,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        textStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 14,
        ),
      ),
      // Bottom sheets: transparent host so AppSheet paints its own rounded
      // panel (a coloured host would double the corner).
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalBackgroundColor: Colors.transparent,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Golden.radiusPanel),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: overlay,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      // Snack bars: small floating pill, not a full-width bar, so they do not
      // cover the shelf or the reader chrome.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Golden.radiusMedium),
        ),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: Golden.s21,
          vertical: Golden.s13,
        ),
      ),
      // Dividers inside overlays match the panel hairline.
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.6),
        thickness: 1,
        space: Golden.s21,
      ),
      // Tooltips follow the same radius family.
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(Golden.radiusSmall),
        ),
        textStyle: TextStyle(color: scheme.onInverseSurface, fontSize: 12),
      ),
      // Chips / segmented controls (filter bar, settings) use full pills.
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: scheme.surfaceContainerHighest.withValues(
          alpha: 0.6,
        ),
        selectedColor: scheme.primaryContainer,
        labelStyle: TextStyle(color: scheme.onSurface, fontSize: 13),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.primary.withValues(alpha: 0.18),
        thumbColor: scheme.primary,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
    );
  }
}
