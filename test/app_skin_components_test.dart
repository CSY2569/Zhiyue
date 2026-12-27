import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/features/library/library_page.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/library/widgets/book_tile.dart';
import 'package:rbwa/features/library/widgets/category_rail.dart';
import 'package:rbwa/features/library/widgets/library_filter_bar.dart';
import 'package:rbwa/features/shell/app_title_bar.dart';
import 'package:rbwa/features/library/models/library_filter.dart';
import 'package:rbwa/src/rust/models/book.dart';

import 'helpers/widget_harness.dart';

ThemeData _theme(AppSkin skin) => AppTheme.forSkin(
      skin,
      Brightness.light,
      palette: readingPaletteFor(ReadingTheme.paper),
    );

Widget _host(
  AppSkin skin,
  Widget child, {
  List<Override> overrides = const [],
}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: _theme(skin),
        home: Scaffold(body: child),
      ),
    );

Book _book({String title = '算法设计'}) => Book(
      id: 1,
      title: title,
      originalPath: '/a.pdf',
      storedPath: '/a.pdf',
      fileType: BookType.pdf,
      pageCount: 575,
      coverPath: null,
      favorite: false,
      categoryId: null,
      lastOpenedAt: '2026-06-29 12:00:00',
      importedAt: 'now',
    );

Widget _tile(AppSkin skin, {String title = '算法设计'}) => _host(
      skin,
      Center(
        child: SizedBox(
          width: 184,
          height: Golden.cellHeightFor(184),
          child: BookTile(
            book: _book(title: title),
            enableDrag: false,
            onTap: () {},
            onToggleFavorite: () {},
            onAssignCategory: () {},
            onDelete: () {},
          ),
        ),
      ),
    );

/// No books; the header and the import button still render (the library page
/// then shows its empty-state guide).
class _EmptyBooks extends LibraryBooksNotifier {
  @override
  Future<List<Book>> build() async => const [];
}

void main() {
  group('category rail uses one structure on every skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: active row is the shared bar and text',
          (tester) async {
        final theme = _theme(skin);
        await tester.pumpWidget(_host(
          skin,
          const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(height: 500, child: CategoryRail(width: 208)),
          ),
          overrides: [
            categoriesProvider.overrideWith(FakeCategoriesNotifier.new),
          ],
        ));
        await tester.pumpAndSettle();

        // The real rail is 208 wide; the top switch still fits in 36px.
        expect(
          tester
              .getSize(
                find.byWidgetPredicate((w) => w is SegmentedButton),
              )
              .height,
          36,
        );
        expect(find.byKey(const Key('rail-active-bar')), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('rail-style-'),
          ),
          findsNothing,
        );
        final label = tester.widget<Text>(find.text('所有文档'));
        expect(label.style?.color, theme.colorScheme.onPrimaryContainer);
        expect(label.style?.fontWeight, FontWeight.w600);
        final material = tester.widget<Material>(
          find
              .ancestor(
                of: find.text('所有文档'),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, Colors.transparent,
            reason: 'the selected row has no full-row accent background');

        // Text-only rows: the rail no longer repeats the title-row entries
        // and drops the decorative icons.
        expect(find.text('最近使用'), findsOneWidget);
        expect(find.text('我的收藏'), findsOneWidget);
        expect(find.text('分类'), findsOneWidget);
        expect(find.text('小说'), findsOneWidget);
        expect(find.text('AI 对话'), findsNothing);
        expect(find.text('全文搜索'), findsNothing);
        expect(find.byIcon(LucideIcons.library), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('format filter uses one segmented control on every skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: three segments, no legacy chip or tab',
          (tester) async {
        await tester.pumpWidget(_host(
          skin,
          const Padding(
            padding: EdgeInsets.all(12),
            child: LibraryFilterBar(),
          ),
        ));
        await tester.pumpAndSettle();

        final segmented = tester.widget<SegmentedButton<LibraryType>>(
          find.byKey(const Key('library-format-filter')),
        );
        expect(segmented.segments, hasLength(3));
        expect(segmented.selected, {LibraryType.all});
        expect(segmented.showSelectedIcon, isFalse);
        for (final label in ['全部格式', 'PDF', '图片']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
        expect(find.byKey(const Key('filter-tab')), findsNothing);
        expect(find.byKey(const Key('filter-chip')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('book tile is always a card on every skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: card chrome, cover radius and shadow',
          (tester) async {
        final spec = SkinSpec.of(skin, Brightness.light);
        await tester.pumpWidget(
          _tile(skin, title: '3D数学基础：图形和游戏开发（第2版）'),
        );
        await tester.pumpAndSettle();

        final card =
            tester.widget<Container>(find.byKey(const Key('book-card')));
        expect(card.padding, const EdgeInsets.all(10));
        final decoration = card.decoration as BoxDecoration;
        expect(decoration.color, spec.glass?.cardFill ?? spec.cardColor);
        expect(decoration.borderRadius, BorderRadius.circular(spec.cardRadius));
        final foreground = card.foregroundDecoration as BoxDecoration;
        expect(foreground.borderRadius, BorderRadius.circular(spec.cardRadius));
        final border = foreground.border as Border;
        expect(border.top.width, 1);
        expect(border.top.color, spec.glass?.cardBorder ?? spec.hairline);
        expect(decoration.boxShadow, equals(spec.cardShadow));
        expect(find.byKey(const Key('book-bare-cover')), findsNothing);
        expect(find.byKey(const Key('book-flat-border')), findsNothing);

        final clip = tester.widget<ClipRRect>(
          find
              .descendant(
                of: find.byKey(const Key('book-cover')),
                matching: find.byType(ClipRRect),
              )
              .first,
        );
        if (skin != AppSkin.glass) {
          expect(spec.radiusSmall, 6);
        }
        expect(clip.borderRadius, BorderRadius.circular(spec.radiusSmall));

        final coverShadows = tester
            .widgetList<Container>(
              find.descendant(
                of: find.byKey(const Key('book-cover')),
                matching: find.byType(Container),
              ),
            )
            .where((c) {
              final d = c.decoration;
              return d is BoxDecoration && (d.boxShadow?.isNotEmpty ?? false);
            })
            .toList();
        expect(coverShadows, hasLength(1));
        expect(
          (coverShadows.single.decoration as BoxDecoration).boxShadow,
          equals(spec.coverShadow),
        );
        // The padded card still fits the grid cell.
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('library title bar variants', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: surface colour and bottom rule',
          (tester) async {
        final theme = _theme(skin);
        final spec = SkinSpec.of(skin, Brightness.light);
        await tester.pumpWidget(_host(skin, const AppTitleBar(title: '智阅')));
        await tester.pumpAndSettle();

        final bar =
            tester.widget<Container>(find.byKey(const Key('title-bar')));
        final decoration = bar.decoration as BoxDecoration;
        expect(
          decoration.color,
          spec.glass?.shellFill ?? theme.colorScheme.surfaceContainerLow,
        );
        final border = decoration.border as Border;
        expect(border.bottom.width, 1);
        expect(border.bottom.color, spec.glass?.shellBorder ?? spec.hairline);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('library page header skin wiring', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: title, count, import button and search',
          (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final theme = _theme(skin);
        await tester.pumpWidget(_host(
          skin,
          const LibraryPage(),
          overrides: [libraryBooksProvider.overrideWith(_EmptyBooks.new)],
        ));
        await tester.pumpAndSettle();

        // The title pill uses the skin's title face at 20 (editorial gets the
        // serif automatically).
        final title = tester.widget<Text>(find.text('我的书库'));
        expect(title.style?.fontFamily, theme.textTheme.titleLarge?.fontFamily);
        expect(title.style?.fontSize, 20);
        if (skin == AppSkin.editorial) {
          expect(title.style?.fontFamily, 'ZhiYueSerif');
        } else {
          expect(title.style?.fontFamily, isNot('ZhiYueSerif'));
        }

        // Holdings line uses labelMedium; graphite numbers are tabular.
        final count = tester.widget<Text>(find.text('共 0 本'));
        expect(count.style?.fontFeatures,
            theme.textTheme.labelMedium?.fontFeatures);
        if (skin == AppSkin.graphite) {
          expect(count.style?.fontFeatures,
              contains(const FontFeature.tabularFigures()));
        }

        // The import entry is always the primary filled button now that it
        // lives in the bottom-right FAB slot.
        final button = tester.widget(find.byKey(const Key('import-button')));
        expect(button, isA<FilledButton>());

        // The search field no longer hardcodes its own border/fill: the
        // theme's InputDecorationTheme decides the look, and every skin now
        // shares the same boxed, card-filled input chrome.
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration?.border, isNull);
        expect(field.decoration?.filled, isNull);
        final decorator =
            tester.widget<InputDecorator>(find.byType(InputDecorator));
        expect(decorator.decoration.border, isA<OutlineInputBorder>());
        expect(decorator.decoration.filled, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  });

  test('graphite label text carries tabular figures from the text theme', () {
    expect(_theme(AppSkin.graphite).textTheme.labelMedium?.fontFeatures,
        contains(const FontFeature.tabularFigures()));
    expect(_theme(AppSkin.graphite).textTheme.labelSmall?.fontFeatures,
        contains(const FontFeature.tabularFigures()));
    expect(_theme(AppSkin.editorial).textTheme.labelMedium?.fontFeatures,
        isNot(contains(const FontFeature.tabularFigures())));
  });
}
