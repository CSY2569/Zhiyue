import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

/// The app skins (皮肤) — see
/// docs/superpowers/specs/2026-12-25-app-skins-design.md and
/// docs/superpowers/specs/2026-12-27-glass-skin-design.md.
/// A skin drives app chrome only; the reading page palette (ReadingPalette)
/// stays independent.
enum AppSkin { editorial, graphite, warm, glass }

AppSkin? parseAppSkin(String raw) {
  for (final s in AppSkin.values) {
    if (s.name == raw) return s;
  }
  return null;
}

/// Title typography tokens for one skin. Replaces the former `serifTitles`
/// boolean so a skin can name its own title face and weights without widgets
/// hard-coding `ZhiYueSerif`/`ZhiYueKai`.
@immutable
class TitleSpec {
  const TitleSpec({
    required this.family,
    required this.applyToTextTheme,
    required this.themeWeight,
    required this.themeLetterSpacing,
    required this.overlayWeight,
    required this.overlayLetterSpacing,
    required this.cardWeight,
  });

  /// Title font family, or null to keep the platform sans.
  final String? family;

  /// Whether the theme's display/headline/title styles carry [family].
  final bool applyToTextTheme;
  final FontWeight themeWeight;
  final double themeLetterSpacing;

  /// Weight / letter spacing used by overlay and settings-section titles.
  final FontWeight overlayWeight;
  final double? overlayLetterSpacing;

  /// Weight used by the AI result-card title.
  final FontWeight cardWeight;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TitleSpec &&
          other.runtimeType == runtimeType &&
          other.family == family &&
          other.applyToTextTheme == applyToTextTheme &&
          other.themeWeight == themeWeight &&
          other.themeLetterSpacing == themeLetterSpacing &&
          other.overlayWeight == overlayWeight &&
          other.overlayLetterSpacing == overlayLetterSpacing &&
          other.cardWeight == cardWeight;

  @override
  int get hashCode => Object.hash(
        family,
        applyToTextTheme,
        themeWeight,
        themeLetterSpacing,
        overlayWeight,
        overlayLetterSpacing,
        cardWeight,
      );
}

/// Material tokens for the translucent glass skin. Only [AppSkin.glass] has a
/// GlassSpec; every other skin leaves it null and keeps its opaque surfaces.
@immutable
class GlassSpec {
  const GlassSpec({
    required this.shellFill,
    required this.shellFallbackFill,
    required this.shellBorder,
    required this.shellHighlight,
    required this.cardFill,
    required this.cardFallbackFill,
    required this.cardBorder,
    required this.cardHighlight,
    required this.shellBlurSigma,
    required this.cardBlurSigma,
    required this.auraBase,
    required this.auraGlowA,
    required this.auraGlowB,
  });

  final Color shellFill;
  final Color shellFallbackFill;
  final Color shellBorder;
  final Color shellHighlight;
  final Color cardFill;
  final Color cardFallbackFill;
  final Color cardBorder;
  final Color cardHighlight;

  final double shellBlurSigma;
  final double cardBlurSigma;

  final Color auraBase;
  final Color auraGlowA;
  final Color auraGlowB;

  /// The same glass with live blur removed and near-opaque fills, used when
  /// the user turns the glass effect off.
  GlassSpec noEffects() => GlassSpec(
        shellFill: shellFallbackFill,
        shellFallbackFill: shellFallbackFill,
        shellBorder: shellBorder,
        shellHighlight: shellHighlight,
        cardFill: cardFallbackFill,
        cardFallbackFill: cardFallbackFill,
        cardBorder: cardBorder,
        cardHighlight: cardHighlight,
        shellBlurSigma: 0,
        cardBlurSigma: 0,
        auraBase: auraBase,
        auraGlowA: auraGlowA,
        auraGlowB: auraGlowB,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlassSpec &&
          other.runtimeType == runtimeType &&
          other.shellFill == shellFill &&
          other.shellFallbackFill == shellFallbackFill &&
          other.shellBorder == shellBorder &&
          other.shellHighlight == shellHighlight &&
          other.cardFill == cardFill &&
          other.cardFallbackFill == cardFallbackFill &&
          other.cardBorder == cardBorder &&
          other.cardHighlight == cardHighlight &&
          other.shellBlurSigma == shellBlurSigma &&
          other.cardBlurSigma == cardBlurSigma &&
          other.auraBase == auraBase &&
          other.auraGlowA == auraGlowA &&
          other.auraGlowB == auraGlowB;

  @override
  int get hashCode => Object.hashAll([
        shellFill,
        shellFallbackFill,
        shellBorder,
        shellHighlight,
        cardFill,
        cardFallbackFill,
        cardBorder,
        cardHighlight,
        shellBlurSigma,
        cardBlurSigma,
        auraBase,
        auraGlowA,
        auraGlowB,
      ]);
}

/// Full color/shape token set for one skin at one brightness.
/// Values are normative (spec §2/§4); do not tweak without updating the spec.
/// The three original skins share shape and shadow geometry; only colors
/// differ (and C keeps its warm accent). The glass skin carries its own
/// geometry, shadows, title face and [GlassSpec].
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
    required this.title,
    required this.glass,
  });

  final Color background, surface, card, text, muted, accent, onAccent;
  final Color accentContainer, onAccentContainer, secondary, onSecondary, error;
  final Color hairline;
  final double radiusSmall, radiusMedium, radiusPanel, cardRadius;
  final List<BoxShadow> panelShadow, cardShadow, coverShadow;
  final TitleSpec title;
  final GlassSpec? glass;

  static SkinColors of(AppSkin skin, Brightness b) => switch ((skin, b)) {
        (AppSkin.editorial, Brightness.light) => _editorialLight,
        (AppSkin.editorial, Brightness.dark) => _editorialDark,
        (AppSkin.graphite, Brightness.light) => _graphiteLight,
        (AppSkin.graphite, Brightness.dark) => _graphiteDark,
        (AppSkin.warm, Brightness.light) => _warmLight,
        (AppSkin.warm, Brightness.dark) => _warmDark,
        (AppSkin.glass, Brightness.light) => _glassLight,
        (AppSkin.glass, Brightness.dark) => _glassDark,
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
          other.title == title &&
          other.glass == glass;

  @override
  int get hashCode => Object.hashAll([
        background, surface, card, text, muted, accent, onAccent,
        accentContainer, onAccentContainer, secondary, onSecondary, error,
        hairline, radiusSmall, radiusMedium, radiusPanel, cardRadius,
        Object.hashAll(panelShadow), Object.hashAll(cardShadow),
        Object.hashAll(coverShadow),
        title,
        glass,
      ]);

  static const _editorialTitle = TitleSpec(
    family: 'ZhiYueSerif',
    applyToTextTheme: true,
    themeWeight: FontWeight.w700,
    themeLetterSpacing: 0.6,
    overlayWeight: FontWeight.w700,
    overlayLetterSpacing: null,
    cardWeight: FontWeight.w600,
  );

  static const _plainTitle = TitleSpec(
    family: null,
    applyToTextTheme: false,
    themeWeight: FontWeight.w600,
    themeLetterSpacing: 0,
    overlayWeight: FontWeight.w600,
    overlayLetterSpacing: 0.3,
    cardWeight: FontWeight.w600,
  );

  static const _glassTitle = TitleSpec(
    family: 'ZhiYueKai',
    applyToTextTheme: true,
    themeWeight: FontWeight.w400,
    themeLetterSpacing: 0,
    overlayWeight: FontWeight.w400,
    overlayLetterSpacing: 0,
    cardWeight: FontWeight.w400,
  );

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
    title: _editorialTitle,
    glass: null,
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
    title: _editorialTitle,
    glass: null,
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
    title: _plainTitle,
    glass: null,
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
    title: _plainTitle,
    glass: null,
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
    title: _plainTitle,
    glass: null,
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
    title: _plainTitle,
    glass: null,
  );

  static const _glassLight = SkinColors(
    background: Color(0xFFEDF2FB), surface: Color(0xFFF4F7FE), card: Color(0xFFF8FAFF),
    text: Color(0xFF182033), muted: Color(0xFF58657C),
    accent: Color(0xFF3357E8), onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFDEE8FF), onAccentContainer: Color(0xFF1E3275),
    secondary: Color(0xFF5D6B8A), onSecondary: Color(0xFFFFFFFF),
    error: Color(0xFFB33C3C), hairline: Color(0x1F1A223A),
    radiusSmall: 10, radiusMedium: 14, radiusPanel: 24, cardRadius: 18,
    panelShadow: [BoxShadow(color: Color(0x1F243A6E), blurRadius: 36, offset: Offset(0, 14))],
    cardShadow: [BoxShadow(color: Color(0x14243A6E), blurRadius: 18, offset: Offset(0, 8))],
    coverShadow: [BoxShadow(color: Color(0x24243A6E), blurRadius: 14, offset: Offset(0, 6))],
    title: _glassTitle,
    glass: _glassLightSpec,
  );

  static const _glassDark = SkinColors(
    background: Color(0xFF11141C), surface: Color(0xFF171B26), card: Color(0xFF1D2230),
    text: Color(0xFFF0F4FF), muted: Color(0xFF96A2BA),
    accent: Color(0xFF8FAEFF), onAccent: Color(0xFF0B1220),
    accentContainer: Color(0xFF27395F), onAccentContainer: Color(0xFFE2ECFF),
    secondary: Color(0xFFA7B3CB), onSecondary: Color(0xFF0E1219),
    error: Color(0xFFFF8A8A), hairline: Color(0x24F0F4FF),
    radiusSmall: 10, radiusMedium: 14, radiusPanel: 24, cardRadius: 18,
    panelShadow: [BoxShadow(color: Color(0x3D000000), blurRadius: 40, offset: Offset(0, 16))],
    cardShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))],
    coverShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6))],
    title: _glassTitle,
    glass: _glassDarkSpec,
  );

  static const _glassLightSpec = GlassSpec(
    shellFill: Color(0x8FFFFFFF),
    shellFallbackFill: Color(0xE0FFFFFF),
    shellBorder: Color(0xE6FFFFFF),
    shellHighlight: Color(0xB3FFFFFF),
    cardFill: Color(0x5CFFFFFF),
    cardFallbackFill: Color(0xBFFFFFFF),
    cardBorder: Color(0xB3FFFFFF),
    cardHighlight: Color(0x80FFFFFF),
    shellBlurSigma: 24,
    cardBlurSigma: 0,
    auraBase: Color(0xFFEDF2FB),
    auraGlowA: Color(0x99C9DBFF),
    auraGlowB: Color(0x7AE4D4FF),
  );

  static const _glassDarkSpec = GlassSpec(
    shellFill: Color(0x941C2436),
    shellFallbackFill: Color(0xE61C2436),
    shellBorder: Color(0x2EFFFFFF),
    shellHighlight: Color(0x33FFFFFF),
    cardFill: Color(0x611C2436),
    cardFallbackFill: Color(0xC71C2436),
    cardBorder: Color(0x24FFFFFF),
    cardHighlight: Color(0x24FFFFFF),
    shellBlurSigma: 24,
    cardBlurSigma: 0,
    auraBase: Color(0xFF11141C),
    auraGlowA: Color(0x8C223B6B),
    auraGlowB: Color(0x7334255B),
  );
}

/// Theme extension carrying the skin's extra tokens that a plain Material
/// [ThemeData] cannot express. Shape tokens are shared across the original
/// three skins; the glass skin carries its own geometry and [GlassSpec].
@immutable
class SkinSpec extends ThemeExtension<SkinSpec> {
  const SkinSpec({
    required this.skin,
    required this.brightness,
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
    required this.title,
    required this.glass,
  });

  final AppSkin skin;
  final Brightness brightness;
  final Color accent, onAccent, mutedText, hairline, cardColor;
  final double panelRadius, cardRadius, radiusMedium, radiusSmall;
  final List<BoxShadow> panelShadow, cardShadow, coverShadow;
  final TitleSpec title;

  /// Effective glass tokens (fallback fills and zero blur when the user turns
  /// the glass effect off); null for the opaque skins.
  final GlassSpec? glass;

  static SkinSpec of(AppSkin skin, Brightness b, {bool glassEffects = true}) {
    final t = SkinColors.of(skin, b);
    final glass = t.glass;
    return SkinSpec(
      skin: skin,
      brightness: b,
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
      title: t.title,
      glass: glass == null ? null : (glassEffects ? glass : glass.noEffects()),
    );
  }

  @override
  SkinSpec copyWith({
    AppSkin? skin, Brightness? brightness,
    Color? accent, Color? onAccent, Color? mutedText, Color? hairline,
    Color? cardColor, double? panelRadius, double? cardRadius,
    double? radiusMedium, double? radiusSmall,
    List<BoxShadow>? panelShadow, List<BoxShadow>? cardShadow,
    List<BoxShadow>? coverShadow,
    TitleSpec? title,
    GlassSpec? glass,
  }) => SkinSpec(
        skin: skin ?? this.skin,
        brightness: brightness ?? this.brightness,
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
        title: title ?? this.title,
        glass: glass ?? this.glass,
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
          other.title == title &&
          other.glass == glass;

  @override
  int get hashCode => Object.hashAll([
        skin, brightness, accent, onAccent, mutedText, hairline, cardColor,
        panelRadius, cardRadius, radiusMedium, radiusSmall,
        Object.hashAll(panelShadow), Object.hashAll(cardShadow),
        Object.hashAll(coverShadow),
        title,
        glass,
      ]);
}
