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
import 'package:rbwa/features/library/widgets/floating_panels.dart';
import 'package:rbwa/features/library/widgets/library_filter_bar.dart';
import 'package:rbwa/features/shell/app_title_bar.dart';
import 'package:rbwa/src/rust/models/book.dart';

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
  group('category rail style variants', () {
    final cases = <(AppSkin, SkinRailStyle)>[
      (AppSkin.editorial, SkinRailStyle.textDot),
      (AppSkin.graphite, SkinRailStyle.rowHighlight),
      (AppSkin.warm, SkinRailStyle.pillHighlight),
    ];
    for (final (skin, style) in cases) {
      testWidgets('${skin.name}: active row uses ${style.name}',
          (tester) async {
        final theme = _theme(skin);
        await tester.pumpWidget(_host(
          skin,
          const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(height: 500, child: CategoryRail(width: 240)),
          ),
        ));
        await tester.pumpAndSettle();

        final marker = find.byKey(Key('rail-style-${style.name}'));
        expect(marker, findsOneWidget,
            reason: 'the selected row should carry its style marker');
        final material = tester.widget<Material>(marker);

        switch (style) {
          case SkinRailStyle.textDot:
            expect(find.byKey(const Key('rail-active-dot')), findsOneWidget);
            expect(material.color, Colors.transparent);
            expect(material.borderRadius, isNull);
            // A paper rail drops the icons: text plus the accent dot only.
            expect(find.byIcon(LucideIcons.library), findsNothing);
          case SkinRailStyle.rowHighlight:
            final spec = SkinSpec.of(skin, Brightness.light);
            expect(material.color, theme.colorScheme.surfaceContainerHighest);
            expect(material.borderRadius,
                BorderRadius.circular(spec.radiusMedium));
            expect(find.byIcon(LucideIcons.library), findsOneWidget);
            expect(find.byKey(const Key('rail-active-dot')), findsNothing);
          case SkinRailStyle.pillHighlight:
            expect(material.color, theme.colorScheme.primaryContainer);
            expect(material.borderRadius, BorderRadius.circular(999));
            expect(find.byIcon(LucideIcons.library), findsOneWidget);
            expect(find.byKey(const Key('rail-active-dot')), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('library filter style variants', () {
    for (final skin in [AppSkin.editorial, AppSkin.graphite]) {
      testWidgets('${skin.name}: underline tabs', (tester) async {
        final theme = _theme(skin);
        await tester.pumpWidget(_host(
          skin,
          const Padding(
            padding: EdgeInsets.all(12),
            child: LibraryFilterBar(),
          ),
        ));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('filter-tab')), findsOneWidget);
        expect(find.byKey(const Key('filter-chip')), findsNothing);
        final indicator =
            tester.widget<Container>(find.byKey(const Key('filter-tab-indicator')));
        expect(indicator.color, theme.colorScheme.primary);
        // The selected tab is the only label in the strong text colour.
        final labels = ['全部格式', 'PDF', '图片'];
        final styles = {
          for (final label in labels)
            label: tester.widget<Text>(find.text(label)).style,
        };
        expect(styles['全部格式']?.color, theme.colorScheme.onSurface);
        expect(styles['PDF']?.color, theme.colorScheme.onSurfaceVariant);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('warm: pill chips with a solid accent selection',
        (tester) async {
      final theme = _theme(AppSkin.warm);
      await tester.pumpWidget(_host(
        AppSkin.warm,
        const Padding(
          padding: EdgeInsets.all(12),
          child: LibraryFilterBar(),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('filter-chip')), findsOneWidget);
      expect(find.byKey(const Key('filter-tab')), findsNothing);
      final selected =
          tester.widget<Material>(find.byKey(const Key('filter-chip-all')));
      expect(selected.color, theme.colorScheme.primary);
      final label = tester.widget<Text>(find.text('全部格式'));
      expect(label.style?.color, theme.colorScheme.onPrimary);
      final unselected =
          tester.widget<Material>(find.byKey(const Key('filter-chip-pdf')));
      expect(unselected.color, theme.colorScheme.primaryContainer);
      expect(tester.takeException(), isNull);
    });
  });

  group('book tile style variants', () {
    testWidgets('editorial: bare cover with the skin shadow',
        (tester) async {
      final spec = SkinSpec.of(AppSkin.editorial, Brightness.light);
      await tester.pumpWidget(_tile(AppSkin.editorial));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('book-card')), findsNothing);
      expect(find.byKey(const Key('book-flat-border')), findsNothing);
      final cover = tester
          .widget<Container>(find.byKey(const Key('book-bare-cover')));
      final decoration = cover.decoration as BoxDecoration;
      expect(decoration.boxShadow, equals(spec.coverShadow));
      // Editorial covers keep the medium radius (6), not the 2px card step.
      expect(spec.radiusMedium, 6);
      expect(decoration.borderRadius,
          BorderRadius.circular(spec.radiusMedium));
      expect(decoration.border, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('graphite: flat cover with a 1px hairline border, no shadow',
        (tester) async {
      final spec = SkinSpec.of(AppSkin.graphite, Brightness.light);
      await tester.pumpWidget(_tile(AppSkin.graphite));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('book-card')), findsNothing);
      expect(find.byKey(const Key('book-bare-cover')), findsNothing);
      final border =
          tester.widget<Container>(find.byKey(const Key('book-flat-border')));
      final decoration = border.decoration as BoxDecoration;
      final outline = decoration.border as Border;
      expect(outline.bottom.width, 1);
      expect(outline.bottom.color, spec.hairline);
      expect(decoration.boxShadow, anyOf(isNull, isEmpty));
      expect(tester.takeException(), isNull);
    });

    testWidgets('warm: padded card, card radius and soft panel shadow',
        (tester) async {
      final spec = SkinSpec.of(AppSkin.warm, Brightness.light);
      await tester.pumpWidget(
        _tile(AppSkin.warm, title: '3D数学基础：图形和游戏开发（第2版）'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('book-flat-border')), findsNothing);
      final card = tester.widget<Container>(find.byKey(const Key('book-card')));
      expect(card.padding, const EdgeInsets.all(10));
      final decoration = card.decoration as BoxDecoration;
      expect(decoration.color, spec.cardColor);
      expect(decoration.borderRadius, BorderRadius.circular(spec.cardRadius));
      expect(decoration.boxShadow, equals(spec.panelShadow));
      // The tightened text block must still fit the grid cell.
      expect(tester.takeException(), isNull);
    });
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
        expect(decoration.color, theme.colorScheme.surface);
        final border = decoration.border as Border?;
        if (skin == AppSkin.warm) {
          // Warm keeps the cream title bar seamless.
          expect(border, isNull);
        } else {
          expect(border, isNotNull);
          expect(border!.bottom.width, 1);
          expect(border.bottom.color, spec.hairline);
        }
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
        final spec = SkinSpec.of(skin, Brightness.light);
        await tester.pumpWidget(_host(
          skin,
          const LibraryPage(),
          overrides: [libraryBooksProvider.overrideWith(_EmptyBooks.new)],
        ));
        await tester.pumpAndSettle();

        // Title uses the text theme (editorial gets the serif automatically).
        final title = tester.widget<Text>(find.text('我的书库'));
        expect(title.style?.fontFamily,
            theme.textTheme.headlineSmall?.fontFamily);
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

        // Import button follows the skin's button style.
        final button = tester.widget(find.byKey(const Key('import-button')));
        if (spec.buttonStyle == SkinButtonStyle.outlinePill) {
          expect(button, isA<OutlinedButton>());
        } else {
          expect(button, isA<FilledButton>());
        }

        // The search field no longer hardcodes its own border/fill: the
        // theme's InputDecorationTheme decides the look.
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration?.border, isNull);
        expect(field.decoration?.filled, isNull);
        final decorator =
            tester.widget<InputDecorator>(find.byType(InputDecorator));
        if (spec.searchStyle == SkinSearchStyle.underline) {
          expect(decorator.decoration.border, isA<UnderlineInputBorder>());
        } else {
          expect(decorator.decoration.border, isA<OutlineInputBorder>());
        }
        if (spec.searchStyle == SkinSearchStyle.pill) {
          expect(decorator.decoration.filled, isTrue);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('floating panels follow the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: panel radius and shadow', (tester) async {
        final spec = SkinSpec.of(skin, Brightness.light);
        await tester.pumpWidget(_host(
          skin,
          const FloatingPanels(
            background: Colors.transparent,
            side: PanelSurface(child: Text('SIDE')),
            content: PanelSurface(child: Text('CONTENT')),
          ),
        ));
        await tester.pumpAndSettle();

        final clips = tester.widgetList<ClipRRect>(
          find.descendant(
            of: find.byType(FloatingPanels),
            matching: find.byType(ClipRRect),
          ),
        );
        expect(clips, hasLength(2));
        for (final clip in clips) {
          expect(clip.borderRadius, BorderRadius.circular(spec.panelRadius));
        }
        final shadowed = tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: find.byType(FloatingPanels),
                matching: find.byType(DecoratedBox),
              ),
            )
            .where((box) {
              final deco = box.decoration;
              return deco is BoxDecoration &&
                  (deco.boxShadow?.isNotEmpty ?? false);
            })
            .length;
        expect(shadowed, spec.panelShadow.isEmpty ? 0 : 2);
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
