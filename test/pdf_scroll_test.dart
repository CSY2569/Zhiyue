import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'helpers/display_calibration.dart';
import 'helpers/widget_harness.dart';
import 'package:rbwa/features/reader/widgets/pdf_page_scroll.dart';
import 'package:rbwa/src/rust/api.dart' as rust;
import 'package:rbwa/src/rust/models/progress.dart' show ViewMode;
import 'package:rbwa/src/rust/pdf/types.dart' show CharBox;

import 'package:rbwa/features/annotation/providers/selection_provider.dart';

/// Fake repository: renders a real-proportioned A4 RGBA page (400x565)
/// without touching Rust.
class _FakeRepo extends ReaderRepository {
  _FakeRepo({
    this.bitmapWidth,
    this.bitmapHeight,
    this.pageWidth = 400,
    this.pageHeight = 565,
  });

  /// Fixed rendered bitmap pixels (a clamped bitmap). When omitted, the
  /// bitmap follows the requested zoom and DPR like the Rust renderer.
  final int? bitmapWidth;
  final int? bitmapHeight;
  final int pageWidth;
  final int pageHeight;

  /// The zoom factors requested from the Rust renderer, in call order.
  final List<double> renderedZooms = [];

  final Map<int, Completer<void>> _gates = {};

  /// Hold [page]'s render (0-indexed) until [releasePage] is called.
  void blockPage(int page) => _gates[page] = Completer<void>();

  void releasePage(int page) => _gates.remove(page)?.complete();

  @override
  Future<rust.PageRenderResult> renderPage(
    int bookId,
    int page,
    double zoom,
    double dpiScale,
  ) async {
    renderedZooms.add(zoom);
    final gate = _gates[page];
    if (gate != null) await gate.future;
    final w = bitmapWidth ??
        (pageWidth * zoom * dpiScale).round().clamp(1, 1 << 20);
    final h = bitmapHeight ??
        (pageHeight * zoom * dpiScale).round().clamp(1, 1 << 20);
    return rust.PageRenderResult(
      width: w,
      height: h,
      pageWidth: pageWidth.toDouble(),
      pageHeight: pageHeight.toDouble(),
      rgba: Uint8List(w * h * 4),
      error: null,
    );
  }

  @override
  Future<rust.CharBoxResult> extractText(int bookId, int page) async {
    // One text line across the page middle (same for every page) so drag
    // selection works on any page of a spread.
    return rust.CharBoxResult(
      boxes: [
        for (var i = 0; i < 10; i++)
          CharBox(char: '字', x: 0.1 + i * 0.07, y: 0.4, w: 0.06, h: 0.05),
      ],
      error: null,
    );
  }

  @override
  Future<bool> pageHasText(int bookId, int page) async => false;
}

/// PdfPageScroll in a [width]x600 box. A narrow width + high zoom makes the
/// page wider than the viewport (regression: overflow / zebra stripes).
Widget _app(
  ViewMode mode, {
  double zoom = 1.2,
  double k = 1.0,
  double width = 800,
  _FakeRepo? repo,
}) =>
    ProviderScope(
      overrides: [
        seededViewer(ViewerState(
          book: testBook(pageCount: 4),
          pageCount: 4,
          zoom: zoom,
          loading: false,
          mode: mode,
        )),
        readerRepositoryProvider.overrideWithValue(repo ?? _FakeRepo()),
        seededDisplayCalibration(k: k),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: 600,
              child: PdfPageScroll(),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('single mode renders pages without hang', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(ViewMode.single));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'single mode exception');
    });
  });

  testWidgets('double-scroll mode renders without hang', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(ViewMode.doubleScroll));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'double-scroll mode exception');
    });
  });

  testWidgets('double-page mode renders without hang', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(ViewMode.doublePage));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: 'double-page mode exception');
    });
  });

  // Regression (originally overflow_repro_test): a 200px viewport with
  // zoom 4.0 makes the page wider than the viewport (100 -> 400px), like
  // zooming a doc against the sidebar.
  for (final mode in ViewMode.values) {
    testWidgets('$mode: page wider than viewport does not overflow',
        (tester) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(_app(mode, zoom: 4.0, width: 200));
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 300));
        await tester.pump();
        final e = tester.takeException();
        expect(e, isNull, reason: '$mode overflow: $e');
        if (mode == ViewMode.single) {
          // Single mode uses UnconstrainedBox; Clip.hardEdge must be set so
          // zooming past the viewport clips the page instead of painting the
          // debug zebra-stripe overflow indicator.
          final boxes = tester
              .widgetList<UnconstrainedBox>(find.byType(UnconstrainedBox));
          expect(boxes, isNotEmpty);
          for (final ub in boxes) {
            expect(ub.clipBehavior, Clip.hardEdge);
          }
        }
      });
    });
  }

  testWidgets('scan prompt anchors to the page top-left (not the viewport)',
      (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(ViewMode.single));
      await tester.pump();
      // The fake repo reports no text layer: the page's own prompt bar shows.
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      // Prompt bars appear on every text-less page in view (per-page
      // state; the viewport cache may pre-build a few pages).
      expect(find.text('扫描识别'), findsWidgets);

      // Structural: the bar is a descendant of the page's Stack (the one
      // hosting the page bitmap), so it scrolls with the page instead of
      // floating over the viewport.
      final pageStack = find
          .ancestor(
              of: find.byType(RawImage).first, matching: find.byType(Stack))
          .first;
      expect(
        find.descendant(of: pageStack, matching: find.text('扫描识别')),
        findsOneWidget,
      );

      // Anchored: the bar's left edge sits at the page origin + (8, 8)
      // (the bar's Row sits 12/4 inside its padding).
      final barLeft = tester.getTopLeft(find
              .ancestor(
                  of: find.text('扫描识别'), matching: find.byType(Row))
              .first) -
          const Offset(12, 4);
      final page = tester.getTopLeft(find.byType(RawImage).first);
      expect(barLeft.dx - page.dx, closeTo(8, 1));
      expect(barLeft.dy - page.dy, closeTo(8, 1));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('within-tier zoom nudge keeps the current page aligned',
      (tester) async {
    // Regression (design fix): a zoom change inside the same 0.5 render tier
    // (1.0 -> 1.1, both quantize to 1.0) doesn't re-render pages, so no new
    // height report arrives. The stride must still track the new display
    // height (physical × new zoom) so the scroll offset stays aligned to the
    // current page -- otherwise the viewport drifts and currentPage desyncs.
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(ViewMode.single, zoom: 1.0));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      final container = ProviderScope.containerOf(
          tester.element(find.byType(PdfPageScroll)));
      // Land on page 1 after the first render + alignment.
      expect(container.read(viewerProvider).currentPage, 1);

      // Nudge the zoom within the same tier (1.0 -> 1.1, both quantize 1.0).
      container.read(viewerProvider.notifier).setZoom(1.1);
      for (var i = 0; i < 10; i++) {
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 50));
      }
      // The current page must still be 1: the re-align on zoom change jumped
      // back to page 1 using the known physical height × new zoom.
      expect(container.read(viewerProvider).currentPage, 1,
          reason: 'within-tier zoom nudge must keep the page aligned');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('page renders at the calibrated display scale (K = 2)',
      (tester) async {
    final repo = _FakeRepo();
    await tester.runAsync(() async {
      // Physical 100% (user zoom 1.0) on a monitor whose K is 2.0 must render
      // at internal scale 2.0 -- the page is physically twice as large.
      await tester.pumpWidget(
          _app(ViewMode.single, zoom: 1.0, k: 2.0, repo: repo));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      expect(repo.renderedZooms, isNotEmpty,
          reason: 'the page bitmap must be requested');
      expect(repo.renderedZooms.first, 2.0,
          reason: 'render zoom must include the monitor calibration K');
      expect(repo.renderedZooms, isNot(contains(1.0)),
          reason: 'user zoom alone must not drive page rendering');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('unclamped bitmap keeps the true page geometry', (tester) async {
    final repo = _FakeRepo();
    await tester.runAsync(() async {
      await tester.pumpWidget(_appMid(ViewMode.single, repo: repo));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 50));
      }
      final container = ProviderScope.containerOf(
          tester.element(find.byType(PdfPageScroll)));
      expect(container.read(pageHeightProvider), closeTo(565, 1e-6));
      expect(container.read(pageWidthProvider), closeTo(400, 1e-6));
      expect(container.read(viewerProvider).currentPage, 10);
      final scrollable =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scrollable.position.pixels, closeTo(9 * (565 + kPageGap), 1.0));
      final pageSize = tester.getSize(find.byType(RawImage).first);
      expect(pageSize.width, closeTo(400, 1.0));
      expect(pageSize.height, closeTo(565, 1.0));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('clamped bitmap keeps the true page geometry and scroll stride',
      (tester) async {
    // The Rust 40MP cap can return a bitmap much smaller than requested. The
    // page must still display, place, and scroll at its true point size.
    final repo = _FakeRepo(
      bitmapWidth: 100,
      bitmapHeight: 141,
      pageWidth: 400,
      pageHeight: 565,
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(_appMid(ViewMode.single, repo: repo));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 50));
      }
      final container = ProviderScope.containerOf(
          tester.element(find.byType(PdfPageScroll)));
      expect(container.read(pageHeightProvider), closeTo(565, 1e-6),
          reason: 'reported physical height must come from the true page size');
      expect(container.read(pageWidthProvider), closeTo(400, 1e-6),
          reason: 'reported physical width must come from the true page size');
      expect(container.read(viewerProvider).currentPage, 10,
          reason: 'alignment must use the true page height stride');
      final scrollable =
          tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scrollable.position.pixels, closeTo(9 * (565 + kPageGap), 1.0),
          reason: 'stride must not shrink with the clamped bitmap');
      final pageSize = tester.getSize(find.byType(RawImage).first);
      expect(pageSize.width, closeTo(400, 1.0),
          reason: 'display width must be true width × display scale');
      expect(pageSize.height, closeTo(565, 1.0),
          reason: 'display height must be true height × display scale');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('placeholder uses the true page size when a bitmap is clamped',
      (tester) async {
    final repo = _FakeRepo(
      bitmapWidth: 100,
      bitmapHeight: 141,
      pageWidth: 400,
      pageHeight: 565,
    );
    repo.blockPage(1);
    addTearDown(() => repo.releasePage(1));
    await tester.runAsync(() async {
      await tester.pumpWidget(
          _app(ViewMode.doubleScroll, zoom: 1.0, repo: repo));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 50));
      }
      final placeholders = find.byKey(const Key('page-placeholder'));
      expect(placeholders, findsWidgets);
      final size = tester.getSize(placeholders.first);
      expect(size.width, closeTo(400, 1.0),
          reason: 'placeholder width must be the true page width');
      expect(size.height, closeTo(565, 1.0),
          reason: 'placeholder height must be the true page height');
      expect(tester.takeException(), isNull);
      repo.releasePage(1);
      await tester.pump();
    });
  });

  testWidgets('changing the display calibration keeps the current page',
      (tester) async {
    final repo = _FakeRepo();
    await tester.runAsync(() async {
      await tester.pumpWidget(_appMid(ViewMode.single, k: 1.0, repo: repo));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      final container = ProviderScope.containerOf(
          tester.element(find.byType(PdfPageScroll)));
      expect(container.read(viewerProvider).currentPage, 10,
          reason: 'must land on the seeded page before the calibration change');

      // The monitor calibration changes under the app (monitor switch or the
      // settings slider): the display scale doubles.
      final saved = await container
          .read(displayCalibrationProvider.notifier)
          .saveManualMultiplier(2.0);
      expect(saved, isTrue);
      for (var i = 0; i < 15; i++) {
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 100));
      }
      expect(container.read(viewerProvider).currentPage, 10,
          reason: 'a calibration change must preserve the reading position');
      expect(repo.renderedZooms, contains(2.0),
          reason: 'the changed display scale must re-render the pages');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    'a page height already known before mount still aligns to the saved page',
    (tester) async {
      // A reopened book often has the same page size as the previous reader,
      // so pageHeightProvider is already set to the value the first render
      // will report. That must not suppress the initial jump to currentPage.
      final repo = _FakeRepo();
      await tester.runAsync(() async {
        await tester.pumpWidget(
          _appMid(
            ViewMode.single,
            repo: repo,
            initialPageHeight: repo.pageHeight.toDouble(),
          ),
        );
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 300));
        await tester.pump();

        final container = ProviderScope.containerOf(
            tester.element(find.byType(PdfPageScroll)));
        expect(container.read(viewerProvider).currentPage, 10);
        final scrollable =
            tester.state<ScrollableState>(find.byType(Scrollable).first);
        expect(
          scrollable.position.pixels,
          closeTo(9 * (repo.pageHeight + kPageGap), 1.0),
          reason: 'the viewport must show the restored page, not page 1',
        );
        expect(tester.takeException(), isNull);
      });
    },
  );

  testWidgets('double-scroll mode: the right page supports selection',
      (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(ViewMode.doubleScroll));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      // The right page (page 1) has its own prompt: both halves of the
      // spread get the scan offer (regression: only the left/current page
      // used to).
      expect(find.text('扫描识别'), findsWidgets);

      // Drag along the text line on the RIGHT page: the selection must be
      // created for page 1.
      final right = tester.getTopLeft(find.byType(RawImage).at(1));
      final rightSize = tester.getSize(find.byType(RawImage).at(1));
      final from = right + Offset(rightSize.width * 0.2, rightSize.height * 0.42);
      final to = right + Offset(rightSize.width * 0.6, rightSize.height * 0.42);
      final gesture = await tester.startGesture(from);
      await gesture.moveTo(to);
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final container = ProviderScope.containerOf(
          tester.element(find.byType(PdfPageScroll)));
      final sel = container.read(selectionProvider).selection;
      expect(sel, isNotNull, reason: 'right page drag should select');
      expect(sel!.page, 1);
      expect(tester.takeException(), isNull);
    });
  });

  // Regression: switching view mode used to reset the scroll position to
  // page 1 because the new ListView/PageView starts at offset 0 and nothing
  // re-aligned it to the current page.
  for (final from in ViewMode.values) {
    for (final to in ViewMode.values) {
      if (from == to) continue;
      testWidgets('switching $from -> $to keeps the current page',
          (tester) async {
        await tester.runAsync(() async {
          await tester.pumpWidget(_appMid(from));
          await tester.pump();
          await Future.delayed(const Duration(milliseconds: 300));
          await tester.pump();
          final container = ProviderScope.containerOf(
              tester.element(find.byType(PdfPageScroll)));
          // After the first render + alignment we are on page 10.
          expect(container.read(viewerProvider).currentPage, 10,
              reason: '$from: must land on page 10 after open');

          container.read(viewerProvider.notifier).setMode(to);
          // Let the new scroll view mount + the post-frame re-align fire.
          for (var i = 0; i < 15; i++) {
            await tester.pump();
            await Future.delayed(const Duration(milliseconds: 100));
          }
          expect(container.read(viewerProvider).currentPage, 10,
              reason: '$from -> $to: current page must be preserved');
          expect(tester.takeException(), isNull);
        });
      });
    }
  }
}

/// A 20-page book opened on page 10 in [mode], for the mode-switch tests.
Widget _appMid(
  ViewMode mode, {
  double k = 1.0,
  _FakeRepo? repo,
  double? initialPageHeight,
}) =>
    ProviderScope(
      overrides: [
        if (initialPageHeight != null)
          pageHeightProvider.overrideWith((ref) => initialPageHeight),
        seededViewer(ViewerState(
          book: testBook(pageCount: 20),
          pageCount: 20,
          currentPage: 10,
          zoom: 1.0,
          loading: false,
          mode: mode,
        )),
        readerRepositoryProvider.overrideWithValue(repo ?? _FakeRepo()),
        seededDisplayCalibration(k: k),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 600,
              child: PdfPageScroll(),
            ),
          ),
        ),
      ),
    );
