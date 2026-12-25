import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';

void main() {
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
        const Color(0xFFB23A2E));
    expect(SkinColors.of(AppSkin.graphite, Brightness.dark).accent,
        const Color(0xFFE0A458));
    expect(SkinColors.of(AppSkin.warm, Brightness.light).accent,
        const Color(0xFFC2673F));
    // Editorial cover shadow is rgba(40,30,15,.12) per spec §3.3.
    expect(SkinColors.of(AppSkin.editorial, Brightness.light).coverShadow.first.color,
        const Color(0x1F281E0F));
  });

  test('parseAppSkin round-trips the known names and rejects others', () {
    expect(parseAppSkin('editorial'), AppSkin.editorial);
    expect(parseAppSkin('graphite'), AppSkin.graphite);
    expect(parseAppSkin('warm'), AppSkin.warm);
    expect(parseAppSkin('unknown'), isNull);
  });

  test('structural variants follow the spec table', () {
    final a = SkinSpec.of(AppSkin.editorial, Brightness.light);
    final b = SkinSpec.of(AppSkin.graphite, Brightness.dark);
    final c = SkinSpec.of(AppSkin.warm, Brightness.light);
    expect(a.searchStyle, SkinSearchStyle.underline);
    expect(b.searchStyle, SkinSearchStyle.boxed);
    expect(c.searchStyle, SkinSearchStyle.pill);
    expect(a.filterStyle, SkinFilterStyle.underlineTabs);
    expect(c.filterStyle, SkinFilterStyle.pillChips);
    expect(a.railStyle, SkinRailStyle.textDot);
    expect(b.railStyle, SkinRailStyle.rowHighlight);
    expect(c.railStyle, SkinRailStyle.pillHighlight);
    expect(a.bookTileStyle, SkinBookTileStyle.bareCover);
    expect(b.bookTileStyle, SkinBookTileStyle.flatBordered);
    expect(c.bookTileStyle, SkinBookTileStyle.card);
    expect(a.buttonStyle, SkinButtonStyle.outlinePill);
    expect(b.buttonStyle, SkinButtonStyle.solidRounded);
    expect(c.buttonStyle, SkinButtonStyle.solidPill);
    expect(a.serifTitles, isTrue);
    expect(b.serifTitles, isFalse);
    expect(c.serifTitles, isFalse);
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
    expect(b.extension<SkinSpec>()!.bookTileStyle, SkinBookTileStyle.flatBordered);
    final c = t(AppSkin.warm, Brightness.light);
    expect(c.colorScheme.primary, const Color(0xFFC2673F));
    expect(c.extension<SkinSpec>()!.panelRadius, 20);
    // Reading palette is attached independently of the skin/brightness.
    expect(a.extension<ReadingPalette>()!.pageTint, ReadingPalette.paper.pageTint);
  });
}
