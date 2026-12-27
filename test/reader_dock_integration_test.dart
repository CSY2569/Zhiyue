import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/widgets/app_panel.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/library_repository.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/ai/widgets/ai_panel_side.dart';
import 'package:rbwa/features/annotation/models/selection.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/reader/providers/panel_layout.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/reader_page.dart';
import 'package:rbwa/features/reader/widgets/reader_dock_panel.dart';
import 'package:rbwa/features/reader/widgets/sidebars/thumbnail_rail.dart';

import 'helpers/display_calibration.dart';
import 'helpers/fake_ai_repo.dart';
import 'helpers/fake_library_repo.dart';
import 'helpers/fake_reader_repo.dart';
import 'helpers/fake_settings.dart';
import 'helpers/widget_harness.dart';

/// Viewer that keeps the seeded state: the reader page's post-frame
/// `openBook` would otherwise replace it with the fake repository's default.
class _SeededViewer extends ViewerNotifier {
  _SeededViewer(super.ref);

  @override
  Future<void> openBook(int bookId, {int? jumpPage}) async {}
}

Widget _app() {
  final book = testBook(pageCount: 4);
  return ProviderScope(
    overrides: [
      viewerProvider.overrideWith((ref) {
        final notifier = _SeededViewer(ref);
        notifier.state = ViewerState(
          book: book,
          pageCount: 4,
          zoom: 1.2,
          loading: false,
        );
        return notifier;
      }),
      readerRepositoryProvider.overrideWithValue(FakeReaderRepository()),
      libraryRepositoryProvider.overrideWithValue(
        FakeLibraryRepository(book: book),
      ),
      settingsRepositoryProvider.overrideWithValue(FakeSettings()),
      aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
      seededDisplayCalibration(k: 1.0),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const ReaderPage(bookId: 1),
    ),
  );
}

Future<void> _pumpReader(WidgetTester tester, {double width = 900}) async {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app());
  await tester.pump();
  // Let the fake page render decode its bitmap (real async work) so the
  // page's loading spinner stops; otherwise pumpAndSettle never ends.
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ReaderPage)));

void main() {
  testWidgets('docked reader sidebar uses the AppPanel chrome with a gutter', (
    tester,
  ) async {
    await _pumpReader(tester);
    final container = _container(tester);
    container
        .read(viewerProvider.notifier)
        .toggleSidebar(SidebarType.thumbnails);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // Thumbnail tiles may still be decoding; the dock tree is already built.
    await tester.pump(const Duration(milliseconds: 50));

    final dock = find.byType(ReaderDockPanel);
    expect(dock, findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(ThumbnailRail),
        matching: find.byType(ReaderDockPanel),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dock, matching: find.byType(AppPanel)),
      findsOneWidget,
    );
    // The resize width is unchanged; the dock adds the 16px gutter.
    expect(tester.getSize(find.byType(ThumbnailRail)).width, 180);
    expect(tester.getSize(dock).width, 180 + readerDockGutter * 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('docked AI panel uses the AppPanel chrome with a gutter', (
    tester,
  ) async {
    await _pumpReader(tester);
    final container = _container(tester);
    container.read(aiProvider.notifier).togglePanel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final dock = find.byType(ReaderDockPanel);
    expect(dock, findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(AiPanelSide),
        matching: find.byType(ReaderDockPanel),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dock, matching: find.byType(AppPanel)),
      findsOneWidget,
    );
    expect(tester.getSize(find.byType(AiPanelSide)).width, 320);
    expect(tester.getSize(dock).width, 320 + readerDockGutter * 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the gutter counts toward the reading-area minimum', (
    tester,
  ) async {
    // 900 - 300 sidebar - 240 AI = 360 without gutters (fits exactly), but
    // 360 - 16 - 16 = 328 with them, so the sidebar must auto-collapse (the
    // AI panel is already at its minimum and cannot shrink further).
    await _pumpReader(tester, width: 900);
    final container = _container(tester);
    final layout = container.read(panelLayoutProvider.notifier);
    layout.resizeSidebar(SidebarType.thumbnails, 120); // 180 -> 300
    layout.resizeAiPanel(-80); // 320 -> 240 (minimum)
    container
        .read(viewerProvider.notifier)
        .toggleSidebar(SidebarType.thumbnails);
    container.read(aiProvider.notifier).togglePanel();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(ThumbnailRail), findsNothing);
    expect(find.text('阅读区空间不足，已自动收起左侧栏'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an active selection is dismissed before back pops the reader', (
    tester,
  ) async {
    await _pumpReader(tester);
    final container = _container(tester);
    final popScope = find.descendant(
      of: find.byType(ReaderPage),
      // PopScope<T> is generic, so match the family, not one raw type.
      matching: find.byWidgetPredicate((widget) => widget is PopScope),
    );
    bool canPop() =>
        (tester.widget(popScope.first) as dynamic).canPop as bool;

    expect(canPop(), isTrue);

    container
        .read(selectionProvider.notifier)
        .updateSelection(
          const Selection(
            page: 0,
            anchorIndex: 0,
            currentIndex: 0,
            text: 'word',
            lineRects: [],
          ),
        );
    await tester.pump();
    expect(
      canPop(),
      isFalse,
      reason: 'back must first clear the selection',
    );

    container.read(selectionProvider.notifier).clear();
    await tester.pump();
    expect(canPop(), isTrue);
    expect(tester.takeException(), isNull);
  });
}
