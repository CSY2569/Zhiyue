import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/app.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/theme_controller.dart';
import 'package:rbwa/core/widgets/nav_pill_button.dart';
import 'package:rbwa/core/widgets/search_field.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/library/library_page.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/library/widgets/category_rail.dart';
import 'package:rbwa/features/library/widgets/library_filter_bar.dart';
import 'package:rbwa/src/rust/models/book.dart';

import 'helpers/fake_settings.dart';
import 'helpers/widget_harness.dart';

/// No books; the docked skeleton, title row and import entry still render.
class _EmptyBooks extends LibraryBooksNotifier {
  @override
  Future<List<Book>> build() async => const [];
}

void main() {
  testWidgets('wide: docked rail, four-button title row and import FAB', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryBooksProvider.overrideWith(_EmptyBooks.new)],
        child: MaterialApp(theme: AppTheme.light(), home: const LibraryPage()),
      ),
    );
    await tester.pumpAndSettle();

    // The docked shell puts the category rail inside the content area; the
    // old floating-panel wrapper no longer exists.
    expect(find.byType(CategoryRail), findsOneWidget);

    // Four home pills in one row: title + library / AI / search.
    final pills = find.byType(NavPillButton);
    expect(pills, findsNWidgets(4));
    // The title pill must shrink-wrap so all four stay on the title row.
    final rowTop = tester.getTopLeft(pills.at(0)).dy;
    for (var i = 1; i < 4; i++) {
      expect(
        tester.getTopLeft(pills.at(i)).dy,
        rowTop,
        reason: 'home pills should all sit on the title row',
      );
    }
    final titlePill = find.ancestor(
      of: find.text('我的书库'),
      matching: find.byType(NavPillButton),
    );
    expect(titlePill, findsOneWidget);
    final title = tester.widget<Text>(find.text('我的书库'));
    final theme = Theme.of(tester.element(find.byType(LibraryPage)));
    expect(title.style?.fontSize, 20);
    expect(title.style?.fontFamily, theme.textTheme.titleLarge?.fontFamily);
    expect(title.style?.fontFamily, 'ZhiYueSerif');
    // The title group is left-aligned at the content margin (docked rail 208
    // + the 24px desktop side padding), not centered by the content Column.
    expect(tester.getTopLeft(titlePill).dx, 208 + 24);

    final pillWidgets = tester.widgetList<NavPillButton>(pills).toList();
    final libraryPill = pillWidgets.singleWhere(
      (p) => p.icon == LucideIcons.library,
    );
    expect(libraryPill.selected, isTrue);
    expect(
      pillWidgets.where((p) => p.icon == LucideIcons.sparkles),
      hasLength(1),
    );
    expect(
      pillWidgets.where((p) => p.icon == LucideIcons.search),
      hasLength(1),
    );
    expect(
      find.descendant(of: pills, matching: find.byIcon(LucideIcons.library)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: pills, matching: find.byIcon(LucideIcons.sparkles)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: pills, matching: find.byIcon(LucideIcons.search)),
      findsOneWidget,
    );

    // Holdings count sits below the title row.
    final count = find.text('共 0 本');
    expect(count, findsOneWidget);
    expect(
      tester.getTopLeft(count).dy,
      greaterThan(tester.getBottomLeft(titlePill).dy),
    );

    // Toolbar: search field + the one format filter, below the title row.
    final search = find.byType(DebouncedSearchField);
    expect(search, findsOneWidget);
    // The toolbar group (search + filter) starts at the same left margin.
    expect(tester.getTopLeft(search).dx, 208 + 24);
    expect(
      tester.getTopLeft(search).dy,
      greaterThan(tester.getBottomLeft(titlePill).dy),
    );
    expect(find.byType(LibraryFilterBar), findsOneWidget);
    for (final label in ['全部格式', 'PDF', '图片']) {
      expect(find.text(label), findsOneWidget);
    }

    // The header no longer carries theme / settings / import actions.
    expect(find.byTooltip('切换主题'), findsNothing);
    expect(find.byTooltip('设置'), findsNothing);

    // Import is the bottom-right 44-high FAB, 24dp from the page edges.
    final importButton = find.byKey(const Key('import-button'));
    expect(importButton, findsOneWidget);
    expect(tester.widget(importButton), isA<FilledButton>());
    expect(tester.getSize(importButton).height, closeTo(44, 0.5));
    final rect = tester.getRect(importButton);
    expect(1280 - rect.right, closeTo(24, 1.0));
    expect(820 - rect.bottom, closeTo(24, 1.0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('short window: the empty guide scrolls instead of overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryBooksProvider.overrideWith(_EmptyBooks.new)],
        child: MaterialApp(theme: AppTheme.light(), home: const LibraryPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('书库为空'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('compact menu', () {
    Future<void> pumpApp(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            seededViewer(const ViewerState(loading: false, error: null)),
            settingsRepositoryProvider.overrideWithValue(FakeSettings()),
          ],
          child: const RbwaApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('compact: window-bar menu opens the category drawer', (
      tester,
    ) async {
      await pumpApp(tester, const Size(640, 800));

      // Compact drops the rail; the title group still starts at the 16px
      // content margin instead of being centered.
      final compactTitle = find.ancestor(
        of: find.text('我的书库'),
        matching: find.byType(NavPillButton),
      );
      expect(compactTitle, findsOneWidget);
      expect(tester.getTopLeft(compactTitle).dx, 16);

      final menu = find.byTooltip('打开书库分类');
      expect(menu, findsOneWidget);
      await tester.tap(menu);
      await tester.pumpAndSettle();

      final drawer = find.byType(Drawer);
      expect(drawer, findsOneWidget);
      expect(
        find.descendant(of: drawer, matching: find.byType(CategoryRail)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: drawer, matching: find.text('所有文档')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('wide: window-bar menu stays hidden', (tester) async {
      await pumpApp(tester, const Size(1280, 820));

      expect(find.byTooltip('打开书库分类'), findsNothing);
      expect(find.byTooltip('返回书库'), findsNothing);
      expect(find.text('智阅'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('rail footer has settings and toggles brightness via the theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(
            FakeSettings(const {'theme': 'light'}),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(height: 500, child: CategoryRail(width: 240)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(CategoryRail)),
    );
    // Kick the lazy controller and let the seeded setting hydrate.
    container.read(themeControllerProvider);
    await tester.pumpAndSettle();

    expect(find.text('设置'), findsOneWidget);
    expect(find.text('明暗'), findsOneWidget);
    expect(container.read(themeControllerProvider), ThemeMode.light);

    await tester.tap(find.text('明暗'));
    await tester.pumpAndSettle();
    expect(container.read(themeControllerProvider), ThemeMode.dark);
    expect(tester.takeException(), isNull);
  });
}
