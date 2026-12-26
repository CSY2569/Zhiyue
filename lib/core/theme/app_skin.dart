import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

/// The three app skins (皮肤) — see
/// docs/superpowers/specs/2026-12-26-ui-unification-design.md.
/// A skin drives app chrome only; the reading page palette (ReadingPalette)
/// stays independent.
enum AppSkin { editorial, graphite, warm }

enum SkinSearchStyle { underline, boxed, pill }
enum SkinFilterStyle { underlineTabs, pillChips }
enum SkinRailStyle { textDot, rowHighlight, pillHighlight }
enum SkinBookTileStyle { bareCover, flatBordered, card }
enum SkinButtonStyle { outlinePill, solidRounded, solidPill }

AppSkin? parseAppSkin(String raw) {
  for (final s in AppSkin.values) {
    if (s.name == raw) return s;
  }
  return null;
}

/// Full color/shape token set for one skin at one brightness.
/// Values are normative (spec §4); do not tweak without updating the spec.
/// All skins share the same shape and shadow geometry; only colors differ
/// (and C keeps its warm accent).
@immutable
class SkinColors {
  const SkinColors({
    required this.background,
    required this.surface,
    required this.card,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.secondary,
    required this.onSecondary,
    required this.error,
    required this.hairline,
    required this.radiusSmall,
    required this.radiusMedium,
    required this.radiusPanel,
    required this.cardRadius,
    required this.panelShadow,
    required this.cardShadow,
    required this.coverShadow,
    required this.serifTitles,
  });

  final Color background, surface, card, text, muted, accent, onAccent;
  final Color accentContainer, onAccentContainer, secondary, onSecondary, error;
  final Color hairline;
  final double radiusSmall, radiusMedium, radiusPanel, cardRadius;
  final List<BoxShadow> panelShadow, cardShadow, coverShadow;
  final bool serifTitles;

  static SkinColors of(AppSkin skin, Brightness b) => switch ((skin, b)) {
        (AppSkin.editorial, Brightness.light) => _editorialLight,
        (AppSkin.editorial, Brightness.dark) => _editorialDark,
        (AppSkin.graphite, Brightness.light) => _graphiteLight,
        (AppSkin.graphite, Brightness.dark) => _graphiteDark,
        (AppSkin.warm, Brightness.light) => _warmLight,
        (AppSkin.warm, Brightness.dark) => _warmDark,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SkinColors && other.runtimeType == runtimeType &&
          other.background == background &&
          other.surface == surface &&
          other.card == card &&
          other.text == text &&
          other.muted == muted &&
          other.accent == accent &&
          other.onAccent == onAccent &&
          other.accentContainer == accentContainer &&
          other.onAccentContainer == onAccentContainer &&
          other.secondary == secondary &&
          other.onSecondary == onSecondary &&
          other.error == error &&
          other.hairline == hairline &&
          other.radiusSmall == radiusSmall &&
          other.radiusMedium == radiusMedium &&
          other.radiusPanel == radiusPanel &&
          other.cardRadius == cardRadius &&
          listEquals(other.panelShadow, panelShadow) &&
          listEquals(other.cardShadow, cardShadow) &&
          listEquals(other.coverShadow, coverShadow) &&
          other.serifTitles == serifTitles;

  @override
  int get hashCode => Object.hashAll([
        background, surface, card, text, muted, accent, onAccent,
        accentContainer, onAccentContainer, secondary, onSecondary, error,
        hairline, radiusSmall, radiusMedium, radiusPanel, cardRadius,
        Object.hashAll(panelShadow), Object.hashAll(cardShadow),
        Object.hashAll(coverShadow),
        serifTitles,
      ]);

  static const _editorialLight = SkinColors(
    background: Color(0xFFF4F0E8), surface: Color(0xFFEFEAE0), card: Color(0xFFFBF8F1),
    text: Color(0xFF23201B), muted: Color(0xFF8A8478),
    accent: Color(0xFF3F6E9E), onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFE5EFF8), onAccentContainer: Color(0xFF2B4A66),
    secondary: Color(0xFF6F6A5E), onSecondary: Color(0xFFFFFFFF),
    error: Color(0xFFA23B30), hairline: Color(0x2423201B),
    radiusSmall: 6, radiusMedium: 10, radiusPanel: 16, cardRadius: 12,
    panelShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 30, offset: Offset(0, 12))],
    cardShadow: [BoxShadow(color: Color(0x11000000), blurRadius: 16, offset: Offset(0, 6))],
    coverShadow: [BoxShadow(color: Color(0x1F281E0F), blurRadius: 10, offset: Offset(0, 4))],
    serifTitles: true,
  );

  static const _editorialDark = SkinColors(
    background: Color(0xFF171513), surface: Color(0xFF1E1B17), card: Color(0xFF221F1A),
    text: Color(0xFFEDE8DD), muted: Color(0xFFA39B8B),
    accent: Color(0xFF8FB6DF), onAccent: Color(0xFF14212E),
    accentContainer: Color(0xFF223549), onAccentContainer: Color(0xFFDCEAF7),
    secondary: Color(0xFF9A9384), onSecondary: Color(0xFF171513),
    error: Color(0xFFE07B70), hairline: Color(0x24EDE8DD),
    radiusSmall: 6, radiusMedium: 10, radiusPanel: 16, cardRadius: 12,
    panelShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 36, offset: Offset(0, 14))],
    cardShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))],
    coverShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4))],
    serifTitles: true,
  );

  static const _graphiteLight = SkinColors(
    background: Color(0xFFFAFAF8), surface: Color(0xFFFFFFFF), card: Color(0xFFFFFFFF),
    text: Color(0xFF1A1917), muted: Color(0xFF77766F),
    accent: Color(0xFF3F6E9E), onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFE5EFF8), onAccentContainer: Color(0xFF2B4A66),
    secondary: Color(0xFF6E6D68), onSecondary: Color(0xFFFFFFFF),
    error: Color(0xFFC2453B), hairline: Color(0x1F000000),
    radiusSmall: 6, radiusMedium: 10, radiusPanel: 16, cardRadius: 12,
    panelShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 30, offset: Offset(0, 12))],
    cardShadow: [BoxShadow(color: Color(0x12000000), blurRadius: 16, offset: Offset(0, 6))],
    coverShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 4))],
    serifTitles: false,
  );

  static const _graphiteDark = SkinColors(
    background: Color(0xFF101112), surface: Color(0xFF16171A), card: Color(0xFF1B1C1F),
    text: Color(0xFFE7E5E0), muted: Color(0xFF8B8A86),
    accent: Color(0xFF8FB6DF), onAccent: Color(0xFF14212E),
    accentContainer: Color(0xFF223549), onAccentContainer: Color(0xFFDCEAF7),
    secondary: Color(0xFFA4A29C), onSecondary: Color(0xFF141312),
    error: Color(0xFFE0776E), hairline: Color(0x1AFFFFFF),
    radiusSmall: 6, radiusMedium: 10, radiusPanel: 16, cardRadius: 12,
    panelShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 36, offset: Offset(0, 14))],
    cardShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))],
    coverShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4))],
    serifTitles: false,
  );

  static const _warmLight = SkinColors(
    background: Color(0xFFF7F3EC), surface: Color(0xFFF2EBDF), card: Color(0xFFFFFFFF),
    text: Color(0xFF2E2A24), muted: Color(0xFF8A8175),
    accent: Color(0xFFC2673F), onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFF0DFD3), onAccentContainer: Color(0xFF2E1A10),
    secondary: Color(0xFF7C8C6E), onSecondary: Color(0xFFFFFFFF),
    error: Color(0xFFB34A34), hairline: Color(0x1A2E2A24),
    radiusSmall: 6, radiusMedium: 10, radiusPanel: 16, cardRadius: 12,
    panelShadow: [BoxShadow(color: Color(0x1A3C2814), blurRadius: 30, offset: Offset(0, 12))],
    cardShadow: [BoxShadow(color: Color(0x1A3C2814), blurRadius: 16, offset: Offset(0, 6))],
    coverShadow: [BoxShadow(color: Color(0x1A3C2814), blurRadius: 10, offset: Offset(0, 4))],
    serifTitles: false,
  );

  static const _warmDark = SkinColors(
    background: Color(0xFF1C1915), surface: Color(0xFF27221C), card: Color(0xFF2B261E),
    text: Color(0xFFEFE9DE), muted: Color(0xFFA29786),
    accent: Color(0xFFD9805C), onAccent: Color(0xFF1B1713),
    accentContainer: Color(0xFF3E2A1F), onAccentContainer: Color(0xFFF0DFD3),
    secondary: Color(0xFF93A283), onSecondary: Color(0xFF1C1915),
    error: Color(0xFFE0876F), hairline: Color(0x1AEFE9DE),
    radiusSmall: 6, radiusMedium: 10, radiusPanel: 16, cardRadius: 12,
    panelShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 36, offset: Offset(0, 14))],
    cardShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))],
    coverShadow: [BoxShadow(color: Color(0x52000000), blurRadius: 10, offset: Offset(0, 4))],
    serifTitles: false,
  );
}

/// Theme extension carrying the skin's extra tokens (and, for now, the legacy
/// structural variants Task 6 removes) that a plain Material [ThemeData] cannot
/// express. Shape tokens are shared across all skins per the unified spec.
@immutable
class SkinSpec extends ThemeExtension<SkinSpec> {
  const SkinSpec({
    required this.skin,
    required this.brightness,
    required this.searchStyle,
    required this.filterStyle,
    required this.railStyle,
    required this.bookTileStyle,
    required this.buttonStyle,
    required this.accent,
    required this.onAccent,
    required this.mutedText,
    required this.hairline,
    required this.cardColor,
    required this.panelRadius,
    required this.cardRadius,
    required this.radiusMedium,
    required this.radiusSmall,
    required this.panelShadow,
    required this.cardShadow,
    required this.coverShadow,
    required this.serifTitles,
  });

  final AppSkin skin;
  final Brightness brightness;
  final SkinSearchStyle searchStyle;
  final SkinFilterStyle filterStyle;
  final SkinRailStyle railStyle;
  final SkinBookTileStyle bookTileStyle;
  final SkinButtonStyle buttonStyle;
  final Color accent, onAccent, mutedText, hairline, cardColor;
  final double panelRadius, cardRadius, radiusMedium, radiusSmall;
  final List<BoxShadow> panelShadow, cardShadow, coverShadow;
  final bool serifTitles;

  static SkinSpec of(AppSkin skin, Brightness b) {
    final t = SkinColors.of(skin, b);
    return SkinSpec(
      skin: skin,
      brightness: b,
      searchStyle: switch (skin) {
        AppSkin.editorial => SkinSearchStyle.underline,
        AppSkin.graphite => SkinSearchStyle.boxed,
        AppSkin.warm => SkinSearchStyle.pill,
      },
      filterStyle: switch (skin) {
        AppSkin.warm => SkinFilterStyle.pillChips,
        _ => SkinFilterStyle.underlineTabs,
      },
      railStyle: switch (skin) {
        AppSkin.editorial => SkinRailStyle.textDot,
        AppSkin.graphite => SkinRailStyle.rowHighlight,
        AppSkin.warm => SkinRailStyle.pillHighlight,
      },
      bookTileStyle: switch (skin) {
        AppSkin.editorial => SkinBookTileStyle.bareCover,
        AppSkin.graphite => SkinBookTileStyle.flatBordered,
        AppSkin.warm => SkinBookTileStyle.card,
      },
      buttonStyle: switch (skin) {
        AppSkin.editorial => SkinButtonStyle.outlinePill,
        AppSkin.graphite => SkinButtonStyle.solidRounded,
        AppSkin.warm => SkinButtonStyle.solidPill,
      },
      accent: t.accent,
      onAccent: t.onAccent,
      mutedText: t.muted,
      hairline: t.hairline,
      cardColor: t.card,
      panelRadius: t.radiusPanel,
      cardRadius: t.cardRadius,
      radiusMedium: t.radiusMedium,
      radiusSmall: t.radiusSmall,
      panelShadow: t.panelShadow,
      cardShadow: t.cardShadow,
      coverShadow: t.coverShadow,
      serifTitles: t.serifTitles,
    );
  }

  @override
  SkinSpec copyWith({
    AppSkin? skin, Brightness? brightness, SkinSearchStyle? searchStyle,
    SkinFilterStyle? filterStyle, SkinRailStyle? railStyle,
    SkinBookTileStyle? bookTileStyle, SkinButtonStyle? buttonStyle,
    Color? accent, Color? onAccent, Color? mutedText, Color? hairline,
    Color? cardColor, double? panelRadius, double? cardRadius,
    double? radiusMedium, double? radiusSmall,
    List<BoxShadow>? panelShadow, List<BoxShadow>? cardShadow,
    List<BoxShadow>? coverShadow,
    bool? serifTitles,
  }) => SkinSpec(
        skin: skin ?? this.skin,
        brightness: brightness ?? this.brightness,
        searchStyle: searchStyle ?? this.searchStyle,
        filterStyle: filterStyle ?? this.filterStyle,
        railStyle: railStyle ?? this.railStyle,
        bookTileStyle: bookTileStyle ?? this.bookTileStyle,
        buttonStyle: buttonStyle ?? this.buttonStyle,
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        mutedText: mutedText ?? this.mutedText,
        hairline: hairline ?? this.hairline,
        cardColor: cardColor ?? this.cardColor,
        panelRadius: panelRadius ?? this.panelRadius,
        cardRadius: cardRadius ?? this.cardRadius,
        radiusMedium: radiusMedium ?? this.radiusMedium,
        radiusSmall: radiusSmall ?? this.radiusSmall,
        panelShadow: panelShadow ?? this.panelShadow,
        cardShadow: cardShadow ?? this.cardShadow,
        coverShadow: coverShadow ?? this.coverShadow,
        serifTitles: serifTitles ?? this.serifTitles,
      );

  @override
  SkinSpec lerp(SkinSpec? other, double t) {
    if (other == null) return this;
    // Skins never cross-fade (no transition animation); step at the midpoint.
    return t < 0.5 ? this : other;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SkinSpec && other.runtimeType == runtimeType &&
          other.skin == skin &&
          other.brightness == brightness &&
          other.searchStyle == searchStyle &&
          other.filterStyle == filterStyle &&
          other.railStyle == railStyle &&
          other.bookTileStyle == bookTileStyle &&
          other.buttonStyle == buttonStyle &&
          other.accent == accent &&
          other.onAccent == onAccent &&
          other.mutedText == mutedText &&
          other.hairline == hairline &&
          other.cardColor == cardColor &&
          other.panelRadius == panelRadius &&
          other.cardRadius == cardRadius &&
          other.radiusMedium == radiusMedium &&
          other.radiusSmall == radiusSmall &&
          listEquals(other.panelShadow, panelShadow) &&
          listEquals(other.cardShadow, cardShadow) &&
          listEquals(other.coverShadow, coverShadow) &&
          other.serifTitles == serifTitles;

  @override
  int get hashCode => Object.hashAll([
        skin, brightness, searchStyle, filterStyle, railStyle, bookTileStyle,
        buttonStyle, accent, onAccent, mutedText, hairline, cardColor,
        panelRadius, cardRadius, radiusMedium, radiusSmall,
        Object.hashAll(panelShadow), Object.hashAll(cardShadow),
        Object.hashAll(coverShadow),
        serifTitles,
      ]);
}
