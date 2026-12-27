import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/data/repositories/translation_repository.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/features/library/library_page.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/settings/settings_page.dart';
import 'package:rbwa/src/rust/models/book.dart';

import '../../test/helpers/fake_ai_repo.dart';
import '../../test/helpers/fake_settings.dart';
import '../../test/helpers/fake_translation_repo.dart';

// ---------------------------------------------------------------------------
// Skin screenshot harness (P3).
//
// This file lives under scripts/ instead of test/ on purpose: `flutter test`
// only collects test/, so these rendering checks never slow down or pollute
// the regular suite. Run it explicitly through scripts/render_skin_screenshots.sh
// (or `flutter test --no-pub scripts/visual/skin_screenshots_test.dart`).
//
// It renders LibraryPage and SettingsPage for the 3 skins x 2 brightnesses
// and writes build/screenshots/{library,settings}-{skin}-{brightness}.png.
// Since the UI unification the library render covers the docked 208px rail
// with its 设置 / 明暗 footer, the four-button home title row, the shared
// search + format filter, the unified book cards and the bottom-right import
// FAB; the settings render covers its 860px content column and in-page header.
// The three skins share one skeleton; only palette, title font and accent
// differ (A/B Mist, C warm).
// Fonts are loaded explicitly because flutter test does not register the
// app's assets with the engine:
//   * ZhiYueSerif     -> assets/fonts/ZhiYueSerif-Bold.otf (bundled)
//   * NotoSansCJK     -> ZHIYUE_SANS_FONT (dev-only; body font stand-in)
//   * LucideIcons     -> ZHIYUE_LUCIDE_FONT (pub cache; package font family
//                        is prefixed, see _loadFonts)
//   * MaterialIcons   -> ZHIYUE_MATERIAL_FONT (Flutter SDK)
// ---------------------------------------------------------------------------

const _serifFamily = 'ZhiYueSerif';
const _kaiFamily = 'ZhiYueKai';
const _sansFamily = 'NotoSansCJK';
const _lucideFamily = 'LucideIcons';
const _lucidePackagedFamily = 'packages/lucide_flutter/LucideIcons';
const _materialFamily = 'MaterialIcons';

const _coverDir = 'scripts/visual/covers';
const _screenshotDir = 'build/screenshots';

const _librarySize = Size(1440, 900);
const _settingsSize = Size(1100, 1400);

String _env(String key, String fallback) {
  final value = Platform.environment[key];
  return value == null || value.isEmpty ? fallback : value;
}

Book _book(int id, String title, String cover, int pages) => Book(
  id: id,
  title: title,
  originalPath: '/x.pdf',
  storedPath: '/x.pdf',
  fileType: BookType.pdf,
  pageCount: pages,
  coverPath: cover,
  favorite: false,
  categoryId: null,
  lastOpenedAt: '2026-10-22 12:00:00',
  importedAt: 'now',
);

/// Four fake books so the shelf shows the unified book cards. Covers are
/// committed under scripts/visual/covers so the render is reproducible.
class _Books extends LibraryBooksNotifier {
  @override
  Future<List<Book>> build() async => [
    _book(1, 'LLMBook-zh', '$_coverDir/c1.png', 56),
    _book(2, 'AI Agents in Depth-zh-CN', '$_coverDir/c2.png', 391),
    _book(3, 'agentic-enterprise-cn', '$_coverDir/c3.png', 310),
    _book(4, 'paperdish-corids', '$_coverDir/c4.png', 88),
  ];
}

/// The category rail otherwise calls the Rust core (unavailable in a widget
/// test); an empty fake gives the rail's normal empty state.
class _EmptyCategories extends CategoriesNotifier {
  @override
  Future<List<Category>> build() async => const [];
}

/// Use the dev Noto Sans SC face for every non-serif style: the shipped app
/// relies on the platform sans, which the test engine does not provide.
TextStyle? _sans(TextStyle? style) {
  if (style == null) return null;
  if (style.fontFamily == _serifFamily || style.fontFamily == _kaiFamily) {
    // Mirror the device's missing-glyph fallback onto the screenshot font.
    return style.copyWith(fontFamilyFallback: const [_sansFamily]);
  }
  return style.copyWith(fontFamily: _sansFamily);
}

TextTheme _sansTheme(TextTheme t) => t.copyWith(
  displayLarge: _sans(t.displayLarge),
  displayMedium: _sans(t.displayMedium),
  displaySmall: _sans(t.displaySmall),
  headlineLarge: _sans(t.headlineLarge),
  headlineMedium: _sans(t.headlineMedium),
  headlineSmall: _sans(t.headlineSmall),
  titleLarge: _sans(t.titleLarge),
  titleMedium: _sans(t.titleMedium),
  titleSmall: _sans(t.titleSmall),
  bodyLarge: _sans(t.bodyLarge),
  bodyMedium: _sans(t.bodyMedium),
  bodySmall: _sans(t.bodySmall),
  labelLarge: _sans(t.labelLarge),
  labelMedium: _sans(t.labelMedium),
  labelSmall: _sans(t.labelSmall),
);

ThemeData _themeFor(AppSkin skin, Brightness brightness) {
  final palette = readingPaletteFor(
    brightness == Brightness.dark ? ReadingTheme.night : ReadingTheme.paper,
  );
  final base = AppTheme.forSkin(skin, brightness, palette: palette);
  final themed = base.copyWith(textTheme: _sansTheme(base.textTheme));

  // Component themes that carry a standalone TextStyle do not inherit
  // ThemeData.textTheme; flutter test renders such text in Ahem, which has no
  // CJK glyphs. Patch those few styles for the screenshots only -- on a real
  // device the platform sans covers them.
  final input = themed.inputDecorationTheme;
  return themed.copyWith(
    popupMenuTheme: themed.popupMenuTheme.copyWith(
      textStyle: _sans(themed.popupMenuTheme.textStyle),
    ),
    dialogTheme: themed.dialogTheme.copyWith(
      contentTextStyle: _sans(themed.dialogTheme.contentTextStyle),
    ),
    snackBarTheme: themed.snackBarTheme.copyWith(
      contentTextStyle: _sans(themed.snackBarTheme.contentTextStyle),
    ),
    tooltipTheme: themed.tooltipTheme.copyWith(
      textStyle: _sans(themed.tooltipTheme.textStyle),
    ),
    chipTheme: themed.chipTheme.copyWith(
      labelStyle: _sans(themed.chipTheme.labelStyle),
      secondaryLabelStyle: _sans(themed.chipTheme.secondaryLabelStyle),
    ),
    inputDecorationTheme: input.copyWith(
      hintStyle: _sans(input.hintStyle),
      labelStyle: _sans(input.labelStyle),
      floatingLabelStyle: _sans(input.floatingLabelStyle),
      helperStyle: _sans(input.helperStyle),
      errorStyle: _sans(input.errorStyle),
      prefixStyle: _sans(input.prefixStyle),
      suffixStyle: _sans(input.suffixStyle),
      counterStyle: _sans(input.counterStyle),
    ),
  );
}

bool _fontsLoaded = false;

Future<void> _loadFonts() async {
  if (_fontsLoaded) return;

  const hint =
      'Run scripts/render_skin_screenshots.sh (it resolves all '
      'font paths) or set the matching ZHIYUE_*_FONT environment variable.';
  final sansPath = _env('ZHIYUE_SANS_FONT', 'build/NotoSansSC-Regular.otf');
  final lucidePath = _env(
    'ZHIYUE_LUCIDE_FONT',
    'build/pubcache/hosted/pub.flutter-io.cn/lucide_flutter-1.96.0/'
        'assets/lucide.ttf',
  );
  final materialPath = _env(
    'ZHIYUE_MATERIAL_FONT',
    'build/flutter-sdk/bin/cache/artifacts/material_fonts/'
        'MaterialIcons-Regular.otf',
  );

  await _loadFont(_serifFamily, 'assets/fonts/ZhiYueSerif-Bold.otf', hint);
  await _loadFont(_kaiFamily, 'assets/fonts/ZhiYueKai-Regular.ttf', hint);
  await _loadFont(_sansFamily, sansPath, hint);
  await _loadFont(_materialFamily, materialPath, hint);
  // Lucide's IconData carries fontPackage: 'lucide_flutter', so Flutter
  // resolves its family to packages/lucide_flutter/LucideIcons. Registering
  // only the bare family leaves every icon as a tofu box. The bare name is
  // registered too for any unprefixed use.
  await _loadFont(_lucideFamily, lucidePath, hint);
  await _loadFont(_lucidePackagedFamily, lucidePath, hint);
  _fontsLoaded = true;
}

Future<void> _loadFont(String family, String path, String hint) async {
  final file = File(path);
  if (!file.existsSync()) {
    fail('Missing font for "$family" at "$path". $hint');
  }
  final bytes = file.readAsBytesSync();
  final data = ByteData.view(
    bytes.buffer,
    bytes.offsetInBytes,
    bytes.lengthInBytes,
  );
  final loader = FontLoader(family)..addFont(Future.value(data));
  await loader.load();
}

/// Let providers, cover decoding and selection animations finish. Image
/// decoding needs real async work, which pumpAndSettle alone does not drive.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  final renderObject = key.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) {
    fail('No RepaintBoundary for $name; the tree did not render.');
  }
  final image = await tester.runAsync(
    () => renderObject.toImage(pixelRatio: 1.0),
  );
  if (image == null) fail('Could not render $name to an image.');
  final data = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  image.dispose();
  if (data == null) fail('Could not encode $name as PNG.');

  final path = '$_screenshotDir/$name.png';
  File(path).writeAsBytesSync(data.buffer.asUint8List());
  debugPrint('wrote $path');
}

String _name(String page, AppSkin skin, Brightness brightness) =>
    '$page-${skin.name}-${brightness.name}';

void main() {
  setUpAll(() {
    Directory(_screenshotDir).createSync(recursive: true);
    for (var i = 1; i <= 4; i++) {
      final cover = File('$_coverDir/c$i.png');
      if (!cover.existsSync()) {
        fail('Missing sample cover ${cover.path}.');
      }
    }
  });

  testWidgets('render library screenshots for every skin and brightness', (
    tester,
  ) async {
    await _loadFonts();
    tester.view.physicalSize = _librarySize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final skin in AppSkin.values) {
      for (final brightness in Brightness.values) {
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: ProviderScope(
              overrides: [
                settingsRepositoryProvider.overrideWithValue(FakeSettings()),
                libraryBooksProvider.overrideWith(_Books.new),
                categoriesProvider.overrideWith(_EmptyCategories.new),
                libraryProgressProvider.overrideWith(
                  (ref) async => <int, int>{},
                ),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: _themeFor(skin, brightness),
                home: const AppBackdrop(child: LibraryPage()),
              ),
            ),
          ),
        );
        await _settle(tester);
        await _capture(tester, key, _name('library', skin, brightness));
      }
    }
  });

  testWidgets('render settings screenshots for every skin and brightness', (
    tester,
  ) async {
    await _loadFonts();
    tester.view.physicalSize = _settingsSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final skin in AppSkin.values) {
      for (final brightness in Brightness.values) {
        // Seed the persisted appearance so the three SegmentedButtons show the
        // combination being rendered instead of their defaults.
        final settings = FakeSettings({
          'app_skin': skin.name,
          'theme': brightness.name,
          'reading_theme': ReadingTheme.auto.name,
        });
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: ProviderScope(
              overrides: [
                settingsRepositoryProvider.overrideWithValue(settings),
                aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
                translationRepositoryProvider.overrideWithValue(
                  FakeTranslationRepo(),
                ),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: _themeFor(skin, brightness),
                home: const AppBackdrop(child: SettingsPage()),
              ),
            ),
          ),
        );
        await _settle(tester);
        await _capture(tester, key, _name('settings', skin, brightness));
      }
    }
  });
}
