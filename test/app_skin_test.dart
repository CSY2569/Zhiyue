import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/theme/skin_controller.dart';
import 'package:rbwa/core/theme/theme_controller.dart';
import 'package:rbwa/core/theme/theme_migration.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';

import 'helpers/fake_settings.dart';

class _ThrowingSettings extends FakeSettings {
  @override
  Future<String?> getSetting(String key) async =>
      throw StateError('Rust core not initialised');
}

void main() {
  test('toggledThemeMode flips explicit and system modes', () {
    expect(toggledThemeMode(ThemeMode.light, Brightness.light),
        ThemeMode.dark);
    expect(toggledThemeMode(ThemeMode.dark, Brightness.dark),
        ThemeMode.light);
    expect(toggledThemeMode(ThemeMode.system, Brightness.dark),
        ThemeMode.light);
    expect(toggledThemeMode(ThemeMode.system, Brightness.light),
        ThemeMode.dark);
  });

  test('each skin has distinct light/dark tokens matching the spec', () {
    expect(SkinColors.of(AppSkin.editorial, Brightness.light).background,
        const Color(0xFFF4F0E8));
    expect(SkinColors.of(AppSkin.editorial, Brightness.dark).background,
        const Color(0xFF171513));
    expect(SkinColors.of(AppSkin.graphite, Brightness.light).background,
        const Color(0xFFFAFAF8));
    expect(SkinColors.of(AppSkin.graphite, Brightness.dark).background,
        const Color(0xFF101112));
    expect(SkinColors.of(AppSkin.warm, Brightness.light).background,
        const Color(0xFFF7F3EC));
    expect(SkinColors.of(AppSkin.warm, Brightness.dark).background,
        const Color(0xFF1C1915));
    expect(SkinColors.of(AppSkin.editorial, Brightness.light).accent,
        const Color(0xFF3F6E9E));
    expect(SkinColors.of(AppSkin.editorial, Brightness.dark).accent,
        const Color(0xFF8FB6DF));
    expect(SkinColors.of(AppSkin.graphite, Brightness.light).accent,
        const Color(0xFF3F6E9E));
    expect(SkinColors.of(AppSkin.graphite, Brightness.dark).accent,
        const Color(0xFF8FB6DF));
    // C keeps the warm palette untouched.
    expect(SkinColors.of(AppSkin.warm, Brightness.light).accent,
        const Color(0xFFC2673F));
  });

  test('the original three skins share geometry and shadow shape', () {
    const expectedShadowColors = {
      (AppSkin.editorial, Brightness.light): (
        panel: Color(0x14000000),
        card: Color(0x11000000),
        cover: Color(0x1F281E0F),
      ),
      (AppSkin.editorial, Brightness.dark): (
        panel: Color(0x33000000),
        card: Color(0x33000000),
        cover: Color(0x66000000),
      ),
      (AppSkin.graphite, Brightness.light): (
        panel: Color(0x14000000),
        card: Color(0x12000000),
        cover: Color(0x14000000),
      ),
      (AppSkin.graphite, Brightness.dark): (
        panel: Color(0x40000000),
        card: Color(0x33000000),
        cover: Color(0x33000000),
      ),
      (AppSkin.warm, Brightness.light): (
        panel: Color(0x1A3C2814),
        card: Color(0x1A3C2814),
        cover: Color(0x1A3C2814),
      ),
      (AppSkin.warm, Brightness.dark): (
        panel: Color(0x40000000),
        card: Color(0x33000000),
        cover: Color(0x52000000),
      ),
    };
    for (final skin in AppSkin.values.where((s) => s != AppSkin.glass)) {
      for (final brightness in Brightness.values) {
        final c = SkinColors.of(skin, brightness);
        final expected = expectedShadowColors[(skin, brightness)]!;
        final label = '${skin.name}/${brightness.name}';
        expect(c.radiusSmall, 6,
            reason: '${skin.name}/${brightness.name} small');
        expect(c.radiusMedium, 10);
        expect(c.radiusPanel, 16);
        expect(c.cardRadius, 12);
        expect(c.panelShadow, hasLength(1));
        expect(c.cardShadow, hasLength(1));
        expect(c.coverShadow, hasLength(1));
        expect(c.panelShadow.single.offset,
            Offset(0, brightness == Brightness.light ? 12 : 14));
        expect(c.panelShadow.single.blurRadius,
            brightness == Brightness.light ? 30 : 36);
        expect(c.cardShadow.single.offset, const Offset(0, 6));
        expect(c.cardShadow.single.blurRadius, 16);
        expect(c.coverShadow.single.offset, const Offset(0, 4));
        expect(c.coverShadow.single.blurRadius, 10);
        expect(c.panelShadow.single.color, expected.panel,
            reason: '$label panel shadow color');
        expect(c.cardShadow.single.color, expected.card,
            reason: '$label card shadow color');
        expect(c.coverShadow.single.color, expected.cover,
            reason: '$label cover shadow color');
      }
    }
  });

  test('Mist only repaints accent roles; other scheme roles keep their seed',
      () {
    const legacySeed = {
      (AppSkin.editorial, Brightness.light): Color(0xFFB23A2E),
      (AppSkin.editorial, Brightness.dark): Color(0xFFD2604F),
      (AppSkin.graphite, Brightness.light): Color(0xFFB8791F),
      (AppSkin.graphite, Brightness.dark): Color(0xFFE0A458),
    };
    for (final skin in AppSkin.values) {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.forSkin(skin, brightness,
            palette: ReadingPalette.paper);
        final seed = legacySeed[(skin, brightness)] ??
            SkinColors.of(skin, brightness).accent;
        final base = ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
        );
        expect(theme.colorScheme.primary,
            SkinColors.of(skin, brightness).accent);
        expect(theme.colorScheme.onSurfaceVariant, base.onSurfaceVariant,
            reason: '${skin.name}/${brightness.name} muted');
        expect(theme.colorScheme.secondaryContainer, base.secondaryContainer);
        expect(theme.colorScheme.tertiaryContainer, base.tertiaryContainer);
      }
    }
  });

  test('parseAppSkin round-trips the known names and rejects others', () {
    expect(parseAppSkin('editorial'), AppSkin.editorial);
    expect(parseAppSkin('graphite'), AppSkin.graphite);
    expect(parseAppSkin('warm'), AppSkin.warm);
    expect(parseAppSkin('glass'), AppSkin.glass);
    expect(parseAppSkin('unknown'), isNull);
  });

  test('forSkin builds scheme, typography and SkinSpec per skin', () {
    ThemeData t(AppSkin s, Brightness b) => AppTheme.forSkin(s, b,
        palette: readingPaletteFor(ReadingTheme.paper));
    final a = t(AppSkin.editorial, Brightness.light);
    expect(a.colorScheme.surface,
        SkinColors.of(AppSkin.editorial, Brightness.light).background);
    expect(a.colorScheme.primary,
        SkinColors.of(AppSkin.editorial, Brightness.light).accent);
    expect(a.textTheme.displaySmall!.fontFamily, 'ZhiYueSerif');
    expect(a.extension<SkinSpec>()!.skin, AppSkin.editorial);
    expect(a.extension<ReadingPalette>(), isNotNull);
    // Text colors follow the skin too (base ThemeData defaults must not win).
    expect(a.textTheme.bodyLarge!.color,
        SkinColors.of(AppSkin.editorial, Brightness.light).text);
    expect(a.textTheme.bodyMedium!.color,
        SkinColors.of(AppSkin.editorial, Brightness.light).text);
    expect(a.textTheme.labelSmall!.color,
        SkinColors.of(AppSkin.editorial, Brightness.light).text);
    final b = t(AppSkin.graphite, Brightness.dark);
    expect(b.colorScheme.surface, const Color(0xFF101112));
    expect(b.textTheme.displaySmall!.fontFamily, isNot('ZhiYueSerif'));
    expect(b.textTheme.bodyLarge!.color, const Color(0xFFE7E5E0));
    expect(b.extension<SkinSpec>()!.title.applyToTextTheme, isFalse);
    final c = t(AppSkin.warm, Brightness.light);
    expect(c.colorScheme.primary, const Color(0xFFC2673F));
    expect(c.extension<SkinSpec>()!.panelRadius, 16);
    // Reading palette is attached independently of the skin/brightness.
    expect(a.extension<ReadingPalette>()!.pageTint, ReadingPalette.paper.pageTint);
  });

  test('editorial serif covers titleMedium/titleSmall but others stay sans',
      () {
    final a = AppTheme.forSkin(AppSkin.editorial, Brightness.light,
        palette: ReadingPalette.paper);
    expect(a.textTheme.titleMedium?.fontFamily, 'ZhiYueSerif');
    expect(a.textTheme.titleSmall?.fontFamily, 'ZhiYueSerif');
    final b = AppTheme.forSkin(AppSkin.graphite, Brightness.light,
        palette: ReadingPalette.paper);
    expect(b.textTheme.titleMedium?.fontFamily, isNot('ZhiYueSerif'));
    expect(b.textTheme.titleSmall?.fontFamily, isNot('ZhiYueSerif'));
  });

  test('skin controller defaults to editorial, hydrates and persists', () async {
    final settings = FakeSettings({'app_skin': 'warm'});
    final c = ProviderContainer(overrides: [
      settingsRepositoryProvider.overrideWithValue(settings),
    ]);
    addTearDown(c.dispose);
    expect(c.read(skinControllerProvider), AppSkin.editorial);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(skinControllerProvider), AppSkin.warm);
    await c.read(skinControllerProvider.notifier).set(AppSkin.graphite);
    expect(settings.writes['app_skin'], 'graphite');
  });

  test('legacy night reading theme migrates to dark theme mode once', () async {
    final settings = FakeSettings({'reading_theme': 'night'});
    await migrateLegacyThemeSettings(settings);
    expect(settings.writes['theme'], 'dark');
    final paper = FakeSettings({'reading_theme': 'parchment'});
    await migrateLegacyThemeSettings(paper);
    expect(paper.writes['theme'], 'light');
    final auto = FakeSettings({'reading_theme': 'auto'});
    await migrateLegacyThemeSettings(auto);
    expect(auto.writes['theme'], isNull);
    final hasSkin = FakeSettings({'reading_theme': 'night', 'app_skin': 'editorial'});
    await migrateLegacyThemeSettings(hasSkin);
    expect(hasSkin.writes['theme'], isNull);
  });

  test('migration tolerates settings read failures and stays idempotent',
      () async {
    final throwing = _ThrowingSettings();
    await migrateLegacyThemeSettings(throwing);
    await migrateLegacyThemeSettings(throwing);
    expect(throwing.writes, isEmpty);

    final settings = FakeSettings({'reading_theme': 'night'});
    await migrateLegacyThemeSettings(settings);
    expect(settings.writes['theme'], 'dark');
    final writesBefore = settings.writes.length;
    await migrateLegacyThemeSettings(settings);
    expect(settings.writes.length, writesBefore);
    expect(settings.writes['theme'], 'dark');
  });

  test('radiusSmall mirrors the per-skin token in SkinSpec', () {
    expect(SkinSpec.of(AppSkin.editorial, Brightness.light).radiusSmall, 6);
    expect(SkinSpec.of(AppSkin.graphite, Brightness.light).radiusSmall, 6);
    expect(SkinSpec.of(AppSkin.warm, Brightness.dark).radiusSmall, 6);
    expect(SkinSpec.of(AppSkin.glass, Brightness.light).radiusSmall, 10);
    expect(SkinSpec.of(AppSkin.glass, Brightness.light).radiusMedium, 14);
    expect(SkinSpec.of(AppSkin.glass, Brightness.light).panelRadius, 24);
    expect(SkinSpec.of(AppSkin.glass, Brightness.light).cardRadius, 18);
  });

  test('glass skin has its own geometry, shadows, title and glass tokens', () {
    for (final brightness in Brightness.values) {
      final c = SkinColors.of(AppSkin.glass, brightness);
      expect(c.glass, isNotNull);
      expect(c.radiusSmall, 10);
      expect(c.radiusMedium, 14);
      expect(c.radiusPanel, 24);
      expect(c.cardRadius, 18);
      expect(c.title.family, 'ZhiYueKai');
      expect(c.title.themeWeight, FontWeight.w400);
      expect(c.panelShadow, hasLength(1));
    }
    final light = SkinSpec.of(AppSkin.glass, Brightness.light);
    expect(light.glass!.shellBlurSigma, 24);
    expect(light.glass!.cardBlurSigma, 0);
    final off = SkinSpec.of(AppSkin.glass, Brightness.light,
        glassEffects: false);
    expect(off.glass!.shellBlurSigma, 0);
    expect(off.glass!.shellFill, light.glass!.shellFallbackFill);
    expect(off.glass!.cardFill, light.glass!.cardFallbackFill);
    // Only the glass skin carries glass tokens.
    for (final skin in AppSkin.values.where((s) => s != AppSkin.glass)) {
      expect(SkinSpec.of(skin, Brightness.light).glass, isNull);
    }
  });

  test('SkinSpec and SkinColors compare by value', () {
    expect(SkinSpec.of(AppSkin.editorial, Brightness.light),
        SkinSpec.of(AppSkin.editorial, Brightness.light));
    expect(SkinSpec.of(AppSkin.editorial, Brightness.light),
        isNot(SkinSpec.of(AppSkin.graphite, Brightness.light)));
    expect(SkinColors.of(AppSkin.warm, Brightness.dark),
        SkinColors.of(AppSkin.warm, Brightness.dark));
    expect(
      SkinSpec.of(AppSkin.editorial, Brightness.light)
          .copyWith(radiusSmall: 9)
          .radiusSmall,
      9,
    );
  });

  test('interaction colours derive from each skin accent', () {
    for (final skin in AppSkin.values) {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.forSkin(skin, brightness,
            palette: ReadingPalette.paper);
        final accent = SkinColors.of(skin, brightness).accent;
        final isLight = brightness == Brightness.light;
        final hover = isLight ? 0.07 : 0.09;
        final pressed = isLight ? 0.12 : 0.15;
        expect(theme.hoverColor, accent.withValues(alpha: hover),
            reason: '${skin.name}/${brightness.name} hover');
        expect(theme.splashColor, accent.withValues(alpha: pressed),
            reason: '${skin.name}/${brightness.name} splash');
        expect(theme.highlightColor, accent.withValues(alpha: pressed),
            reason: '${skin.name}/${brightness.name} highlight');
        expect(theme.focusColor, accent.withValues(alpha: 0.18),
            reason: '${skin.name}/${brightness.name} focus');
      }
    }
  });
}
