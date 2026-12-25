import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rbwa/core/theme/app_skin.dart';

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
}
