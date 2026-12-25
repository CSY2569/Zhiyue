import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/data/repositories/search_repository.dart';
import 'package:rbwa/data/repositories/translation_repository.dart';
import 'package:rbwa/features/bilingual/widgets/engine_settings_card.dart';
import 'package:rbwa/features/bilingual/widgets/translated_pane.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/search/search_page.dart';
import 'package:rbwa/features/screenshot/free_screenshot_overlay.dart';
import 'package:rbwa/features/screenshot/screenshot_provider.dart';
import 'package:rbwa/src/rust/api.dart' as rust;
import 'package:rbwa/src/rust/models/book.dart';
import 'package:rbwa/src/rust/models/translate.dart';

import 'helpers/fake_translation_repo.dart';
import 'helpers/widget_harness.dart';

ThemeData _theme(AppSkin skin) => AppTheme.forSkin(
  skin,
  Brightness.light,
  palette: readingPaletteFor(ReadingTheme.paper),
);

/// Semantic status chip colors are fixed across skins (green / blue / red /
/// grey); only the chip's radius follows the skin.
const _statusCases = <(EngineStatus, String, Color)>[
  (
    EngineStatus(
      kind: EngineStatusKind.installed,
      phase: '',
      progress: 1,
      version: '1.0.0',
      sizeBytes: 1024,
      error: null,
      bundled: true,
    ),
    '已内置',
    Colors.green,
  ),
  (
    EngineStatus(
      kind: EngineStatusKind.installing,
      phase: '下载中',
      progress: 0.5,
      version: '',
      sizeBytes: 0,
      error: null,
      bundled: false,
    ),
    '安装中',
    Colors.blue,
  ),
  (
    EngineStatus(
      kind: EngineStatusKind.failed,
      phase: '',
      progress: 0,
      version: '',
      sizeBytes: 0,
      error: '安装失败',
      bundled: false,
    ),
    '失败',
    Colors.red,
  ),
  (
    EngineStatus(
      kind: EngineStatusKind.notInstalled,
      phase: '',
      progress: 0,
      version: '',
      sizeBytes: 0,
      error: null,
      bundled: false,
    ),
    '未找到',
    Colors.grey,
  ),
];

/// Minimal search backend: returns canned hits for any query.
class _FakeSearchRepo extends SearchRepository {
  _FakeSearchRepo(this.hits);

  final List<rust.SearchHit> hits;

  @override
  Future<rust.SearchResult> searchBooks(String query, {int? limit}) async =>
      rust.SearchResult(hits: hits, error: null);

  @override
  Future<String> indexStatus(int bookId) async => 'ready';
}

/// Fake books list for the search result headers.
class _FakeBooksNotifier extends LibraryBooksNotifier {
  @override
  Future<List<Book>> build() async => const [
    Book(
      id: 1,
      title: '量子计算导论',
      originalPath: '/1.pdf',
      storedPath: '/1.pdf',
      fileType: BookType.pdf,
      pageCount: 10,
      favorite: false,
      categoryId: null,
      importedAt: 'now',
    ),
  ];
}

Future<void> _pumpEngineCard(
  WidgetTester tester,
  AppSkin skin,
  FakeTranslationRepo repo,
) async {
  await tester.pumpWidget(
    ProviderScope(
      // A fresh repo must get a fresh provider container; without a distinct
      // key Flutter reuses the ProviderScope and keeps the previous status.
      key: ValueKey(repo),
      overrides: [translationRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: _theme(skin),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: EngineSettingsCard(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens screenshot mode, then forces the provider into the failure preview
/// phase so the result card is drawn without running a real capture.
Future<void> _pumpFailurePreview(WidgetTester tester, AppSkin skin) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: _theme(skin),
        home: const Scaffold(body: SizedBox.expand()),
      ),
    ),
  );
  final context = tester.element(find.byType(Scaffold));
  final container = ProviderScope.containerOf(context);
  container
      .read(screenshotProvider.notifier)
      .begin(Overlay.of(context, rootOverlay: true));
  await tester.pump();
  container.read(screenshotProvider.notifier).state = const ScreenshotState(
    phase: ScreenshotPhase.preview,
    error: '截图失败',
  );
  await tester.pump();
}

void main() {
  group('engine status chip follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: radiusMedium and fixed semantic colors', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);

        for (final (status, label, color) in _statusCases) {
          final repo = FakeTranslationRepo()..engineStatus = status;
          await _pumpEngineCard(tester, skin, repo);

          final chip = find.byKey(const Key('engine-status-chip'));
          expect(chip, findsOneWidget);
          final decoration =
              tester.widget<Container>(chip).decoration as BoxDecoration;
          expect(
            decoration.borderRadius,
            BorderRadius.circular(spec.radiusMedium),
          );
          // The status color is a fixed semantic hue, not a skin color; the
          // fill is the same hue at 12% alpha.
          expect(decoration.color, color.withValues(alpha: 0.12));
          final labelText = tester.widget<Text>(
            find.descendant(of: chip, matching: find.text(label)),
          );
          expect(labelText.style?.color, color);
          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  group('screenshot failure preview card follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: radiusMedium and theme surface', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);
        final theme = _theme(skin);

        await _pumpFailurePreview(tester, skin);

        expect(find.byType(FreeScreenshotOverlay), findsOneWidget);
        final card = find.byKey(const Key('screenshot-preview-card'));
        expect(card, findsOneWidget);
        final material = tester.widget<Material>(card);
        expect(material.borderRadius, BorderRadius.circular(spec.radiusMedium));
        expect(material.color, theme.colorScheme.surfaceContainerHigh);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('search page smoke', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: result header uses the skin primary', (
        tester,
      ) async {
        final theme = _theme(skin);
        final repo = _FakeSearchRepo(const [
          rust.SearchHit(bookId: 1, page: 2, snippet: '…介绍量子计算的基础概念…'),
        ]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              searchRepositoryProvider.overrideWithValue(repo),
              libraryBooksProvider.overrideWith(_FakeBooksNotifier.new),
            ],
            child: MaterialApp(theme: theme, home: const SearchPage()),
          ),
        );
        await tester.enterText(find.byType(TextField), '量子');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();

        final title = tester.widget<Text>(find.text('量子计算导论'));
        expect(title.style?.color, theme.colorScheme.primary);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('translated pane smoke', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: missing-engine guide follows the theme', (
        tester,
      ) async {
        final theme = _theme(skin);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              translationRepositoryProvider.overrideWithValue(
                FakeTranslationRepo(),
              ),
              defaultViewer(book: testBook(pageCount: 3), currentPage: 2),
            ],
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: TranslatedColumn()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('未找到翻译引擎'), findsOneWidget);
        final message = tester.widget<Text>(find.textContaining('对照阅读由内置的'));
        expect(message.style?.color, theme.colorScheme.onSurfaceVariant);
        expect(tester.takeException(), isNull);
      });
    }
  });

  test('search page and translated pane use no hardcoded colors', () {
    for (final path in [
      'lib/features/search/search_page.dart',
      'lib/features/bilingual/widgets/translated_pane.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(
        src.contains('Colors.'),
        isFalse,
        reason: '$path must take interface colors from the theme',
      );
      expect(
        src.contains('Color(0x'),
        isFalse,
        reason: '$path must not carry a literal Color',
      );
    }
  });
}
