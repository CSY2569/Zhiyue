import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/reader/widgets/pdf_page_scroll.dart';
import 'package:rbwa/platform/platform_host.dart';

import 'helpers/display_calibration.dart';
import 'helpers/fake_reader_repo.dart';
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

Widget _app({
  required double zoom,
  required double k,
  required bool fitToWidth,
  ValueNotifier<double>? width,
}) => ProviderScope(
  overrides: [
    seededViewer(
      ViewerState(
        book: testBook(pageCount: 4),
        pageCount: 4,
        zoom: zoom,
        loading: false,
        fitToWidth: fitToWidth,
      ),
    ),
    readerRepositoryProvider.overrideWithValue(FakeReaderRepository()),
    seededDisplayCalibration(k: k),
  ],
  child: MaterialApp(
    home: Scaffold(
      body: Center(
        child: width == null
            ? const SizedBox(
                width: 500,
                height: 800,
                child: PdfPageScroll(),
              )
            : ValueListenableBuilder<double>(
                valueListenable: width,
                builder: (context, value, _) => SizedBox(
                  width: value,
                  height: 800,
                  child: const PdfPageScroll(),
                ),
              ),
      ),
    ),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await Future<void>.delayed(const Duration(milliseconds: 300));
  await tester.pump();
  for (var i = 0; i < 20; i++) {
    await tester.pump();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  tearDown(() => PlatformHost.install(const _MouseHost()));

  testWidgets('touch width-fit leaves 5 logical pixels on each side', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    PlatformHost.install(const _TouchHost());

    await tester.runAsync(() async {
      await tester.pumpWidget(
        _app(zoom: 1.0, k: 2.0, fitToWidth: true),
      );
      await _settle(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(PdfPageScroll)),
      );
      expect(container.read(viewerProvider).fitToWidth, isTrue);
      expect(container.read(viewerProvider).zoom, closeTo(0.6125, 1e-6));

      final raw = find.byType(RawImage).first;
      final width = tester.getSize(raw).width;
      expect(width, closeTo(490, 0.75));
      expect((500 - width) / 2, greaterThanOrEqualTo(4.99));
      expect(tester.getCenter(raw).dx, closeTo(250, 0.75));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('touch single pages scroll horizontally when wider than viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    PlatformHost.install(const _TouchHost());

    await tester.runAsync(() async {
      await tester.pumpWidget(
        _app(zoom: 1.5, k: 1.0, fitToWidth: false),
      );
      await _settle(tester);

      final raw = find.byType(RawImage).first;
      expect(tester.getSize(raw).width, closeTo(600, 0.75));
      final horizontal = find.ancestor(
        of: raw,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.right,
        ),
      );
      expect(horizontal, findsOneWidget);
      final position = tester.state<ScrollableState>(horizontal).position;
      final before = position.pixels;
      await tester.dragFrom(
        tester.getCenter(raw),
        const Offset(-100, 0),
      );
      await tester.pump();
      expect(position.pixels, greaterThan(before));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('touch width-fit follows the reading width (portrait to wider)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    PlatformHost.install(const _TouchHost());
    final width = ValueNotifier<double>(500);
    addTearDown(width.dispose);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        _app(zoom: 1.0, k: 2.0, fitToWidth: true, width: width),
      );
      await _settle(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(PdfPageScroll)),
      );
      expect(container.read(viewerProvider).zoom, closeTo(0.6125, 1e-6));

      width.value = 700;
      await tester.pump();
      await _settle(tester);

      expect(container.read(viewerProvider).fitToWidth, isTrue);
      expect(container.read(viewerProvider).zoom, closeTo(0.8625, 1e-6));
      final viewRect = tester.getRect(find.byType(PdfPageScroll));
      final pageRect = tester.getRect(find.byType(RawImage).first);
      expect(pageRect.width, closeTo(690, 0.75));
      expect(pageRect.left - viewRect.left, greaterThanOrEqualTo(4.99));
      expect(viewRect.right - pageRect.right, greaterThanOrEqualTo(4.99));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('desktop single mode keeps clipping without horizontal pan', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    PlatformHost.install(const _MouseHost());

    await tester.runAsync(() async {
      await tester.pumpWidget(
        _app(zoom: 1.5, k: 1.0, fitToWidth: false),
      );
      await _settle(tester);

      final raw = find.byType(RawImage).first;
      expect(
        find.ancestor(
          of: raw,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.right,
          ),
        ),
        findsNothing,
      );
      expect(find.byType(UnconstrainedBox), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
