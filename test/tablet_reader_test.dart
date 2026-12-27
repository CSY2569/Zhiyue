import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/library_repository.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/ai/widgets/ai_panel_side.dart';
import 'package:rbwa/features/reader/providers/reader_chrome_autohide.dart';
import 'package:rbwa/features/reader/providers/reader_tap_provider.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/reader_page.dart';
import 'package:rbwa/features/reader/widgets/overlay_panel.dart';
import 'package:rbwa/features/reader/widgets/pdf_page_scroll.dart';
import 'package:rbwa/features/reader/widgets/reader_dock_panel.dart';
import 'package:rbwa/features/reader/widgets/reader_toolbar.dart';
import 'package:rbwa/features/reader/widgets/sidebars/thumbnail_rail.dart';
import 'package:rbwa/features/reader/widgets/tablet_reader_chrome.dart';
import 'package:rbwa/platform/platform_host.dart';

import 'helpers/display_calibration.dart';
import 'helpers/fake_ai_repo.dart';
import 'helpers/fake_library_repo.dart';
import 'helpers/fake_reader_repo.dart';
import 'helpers/fake_settings.dart';
import 'helpers/widget_harness.dart';

class _TouchHost extends PlatformHost {
  const _TouchHost();

  @override
  bool get touch => true;
}

class _MouseHost extends PlatformHost {
  const _MouseHost();

  @override
  bool get touch => false;
}

class _SeededViewer extends ViewerNotifier {
  _SeededViewer(super.ref);

  @override
  Future<void> openBook(int bookId, {int? jumpPage}) async {}
}

const _hiddenKey = Key('tablet-reader-chrome-overlay');

Future<void> _pumpReader(
  WidgetTester tester, {
  Map<String, String> settings = const {},
  double width = 900,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final book = testBook(pageCount: 4);
  await tester.pumpWidget(
    ProviderScope(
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
        settingsRepositoryProvider.overrideWithValue(FakeSettings(settings)),
        aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
        seededDisplayCalibration(k: 1.0),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const ReaderPage(bookId: 1),
      ),
    ),
  );
  await tester.pump();
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump();
}

bool _isChromeHidden(WidgetTester tester) {
  final finder = find.byKey(_hiddenKey);
  if (finder.evaluate().isEmpty) return false;
  return tester.widget<IgnorePointer>(finder).ignoring;
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ReaderPage)));

void main() {
  setUp(() => PlatformHost.install(const _TouchHost()));
  tearDown(() => PlatformHost.install(const _MouseHost()));

  testWidgets('tablet reader uses one toolbar and auto-hides its chrome',
      (tester) async {
    await _pumpReader(tester);

    expect(find.byType(TabletReaderChrome), findsOneWidget);
    expect(find.byType(ReaderToolbar), findsOneWidget);
    expect(find.byType(ReaderDockPanel), findsNothing);
    expect(find.text('测试书'), findsOneWidget);
    expect(find.byType(PdfPageScroll), findsOneWidget);
    expect(_isChromeHidden(tester), isFalse);

    // The title bar's explicit hide action hides immediately.
    await tester.tap(find.byTooltip('收起界面'));
    await tester.pump();
    expect(_isChromeHidden(tester), isTrue);

    // A middle tap shows it again.
    _container(tester).read(readerTapProvider.notifier).report(0.5);
    await tester.pump();
    expect(_isChromeHidden(tester), isFalse);

    // Idle for the 3 second window hides it again.
    await tester.pump(const Duration(seconds: 4));
    expect(_isChromeHidden(tester), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto-hide off docks the chrome and center tap does not hide it',
      (tester) async {
    await _pumpReader(
      tester,
      settings: const {'reader_chrome_autohide': 'false'},
    );
    final container = _container(tester);
    for (var i = 0; i < 5 && container.read(readerChromeAutohideProvider); i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(container.read(readerChromeAutohideProvider), isFalse);
    await tester.pump();

    // No floating visibility wrapper exists in the docked mode.
    expect(find.byKey(_hiddenKey), findsNothing);
    expect(find.byType(TabletReaderChrome), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(_hiddenKey), findsNothing);
    expect(find.byType(TabletReaderChrome), findsOneWidget);

    container.read(readerTapProvider.notifier).report(0.5);
    await tester.pump();
    expect(find.byType(TabletReaderChrome), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet side panels float, pause auto-hide, and open one at a time',
      (tester) async {
    await _pumpReader(tester);
    final container = _container(tester);

    container
        .read(viewerProvider.notifier)
        .toggleSidebar(SidebarType.thumbnails);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ReaderDockPanel), findsNothing);
    expect(find.byType(OverlayPanel), findsOneWidget);
    expect(find.byType(ThumbnailRail), findsOneWidget);
    expect(tester.getTopLeft(find.byType(OverlayPanel)).dx, 12);
    // The reading area stays full-width behind the overlay.
    expect(tester.getSize(find.byType(PdfPageScroll)).width, 900);

    // The open panel forces the chrome visible even after the idle window.
    await tester.pump(const Duration(seconds: 4));
    expect(_isChromeHidden(tester), isFalse);

    // Opening AI closes the left sidebar and leaves one floating panel.
    container.read(aiProvider.notifier).togglePanel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ThumbnailRail), findsNothing);
    expect(find.byType(AiPanelSide), findsOneWidget);
    expect(find.byType(OverlayPanel), findsNothing);
    expect(_isChromeHidden(tester), isFalse);

    // Closing AI leaves the chrome visible and resumes the idle timer.
    container.read(aiProvider.notifier).togglePanel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AiPanelSide), findsNothing);
    expect(_isChromeHidden(tester), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping the zoom percentage opens the slider sheet',
      (tester) async {
    await _pumpReader(tester);
    await tester.tap(find.text('120%'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('缩放'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);

    Navigator.of(tester.element(find.byType(ReaderPage))).pop();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tablet toolbar fits at the 700dp boundary and larger text',
      (tester) async {
    await _pumpReader(tester, width: 700, textScale: 1.3);
    expect(find.byType(TabletReaderChrome), findsOneWidget);
    expect(find.byType(ReaderToolbar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('entering a tablet reader closes a previously open AI panel',
      (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final book = testBook(pageCount: 4);
    final container = ProviderContainer(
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
    );
    addTearDown(container.dispose);
    container.read(aiProvider.notifier).togglePanel();
    expect(container.read(aiProvider).aiPanelOpen, isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ReaderPage(bookId: 1),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(container.read(aiProvider).aiPanelOpen, isFalse);
    expect(tester.takeException(), isNull);
  });
}
