import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/reader/providers/bitmap_cache.dart';
import 'package:rbwa/features/reader/widgets/pdf_page_scroll.dart';
import 'package:rbwa/src/rust/api.dart' as rust;

/// Counts renders so a cache-key change is observable without Rust.
class _CountingRepo extends ReaderRepository {
  int renderCalls = 0;

  @override
  Future<rust.PageRenderResult> renderPage(
    int bookId,
    int page,
    double zoom,
    double dpiScale,
  ) async {
    renderCalls++;
    const w = 4, h = 4;
    return rust.PageRenderResult(
      width: w,
      height: h,
      pageWidth: w.toDouble(),
      pageHeight: h.toDouble(),
      rgba: Uint8List(w * h * 4),
      error: null,
    );
  }
}

void main() {
  // decodeRgbaImage needs the real event loop, so the DPR-key test runs as a
  // plain async test outside testWidgets' FakeAsync zone.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('zoom tier quantization', () {
    test('rounds UP so the first render is already sharp', () {
      // The default reader zoom (1.2) used to snap to 1.0 and then re-render
      // at 1.5; now it starts at 1.5 directly.
      expect(BitmapCache.quantizeZoom(1.2), 1.5);
      expect(BitmapCache.quantizeZoom(1.5), 1.5);
      expect(BitmapCache.quantizeZoom(1.51), 2.0);
      expect(BitmapCache.quantizeZoom(2.0), 2.0);
    });

    test('clamps to the supported range', () {
      expect(BitmapCache.quantizeZoom(0.1), 0.5);
      expect(BitmapCache.quantizeZoom(9.0), 4.0);
    });

    test('dynamic max lets physical zoom 400% use internal scale 4K', () {
      expect(BitmapCache.quantizeZoom(4.6, maxZoom: 6.0), 5.0);
      expect(BitmapCache.quantizeZoom(9.0, maxZoom: 6.0), 6.0);
    });

    test('a sub-0.5 maxZoom still returns the 0.5 floor without throwing', () {
      // readerMaxRenderScaleProvider is 4.0 * k; a tiny calibration can put it
      // below the 0.5 floor. Clamping must not throw ArgumentError.
      expect(BitmapCache.quantizeZoom(1.0, maxZoom: 0.1), 0.5);
      expect(BitmapCache.quantizeZoom(0.1, maxZoom: 0.25), 0.5);
    });

    test('a non-finite maxZoom uses the 0.5 floor', () {
      expect(BitmapCache.quantizeZoom(1.0, maxZoom: double.nan), 0.5);
      expect(BitmapCache.quantizeZoom(1.0, maxZoom: double.infinity), 0.5);
    });

    test('an off-grid maxZoom is itself the top tier', () {
      expect(BitmapCache.quantizeZoom(9.0, maxZoom: 5.2), 5.2);
      expect(BitmapCache.quantizeZoom(5.1, maxZoom: 5.2), 5.2);
    });
  });

  test('a DPR change does not reuse one page/zoom-tier bitmap', () async {
    final repo = _CountingRepo();
    final cache = BitmapCache(repo);

    expect(
      await cache.getOrFetch(bookId: 1, page: 0, zoom: 1.0, dpiScale: 1.0),
      isNotNull,
    );
    expect(
      await cache.getOrFetch(bookId: 1, page: 0, zoom: 1.0, dpiScale: 2.0),
      isNotNull,
    );
    expect(repo.renderCalls, 2);
    expect(cache.length, 2);

    // The same DPR still reuses its own entry.
    await cache.getOrFetch(bookId: 1, page: 0, zoom: 1.0, dpiScale: 2.0);
    expect(repo.renderCalls, 2);
  });

  test('getOrFetch still renders when maxZoom is below the 0.5 floor', () async {
    final repo = _CountingRepo();
    final cache = BitmapCache(repo);

    final image = await cache.getOrFetch(
      bookId: 1,
      page: 0,
      zoom: 1.0,
      dpiScale: 1.0,
      maxZoom: 0.1,
    );

    expect(image, isNotNull);
    expect(repo.renderCalls, 1);
    expect(cache.length, 1);
  });

  group('adaptive render DPI', () {
    test('caps browsing renders at 2x on a high-DPI phone', () {
      expect(effectiveRenderDpi(3.0, 1.0), 2.0);
      expect(effectiveRenderDpi(3.5, 1.2), 2.0);
      expect(effectiveRenderDpi(2.75, 1.4), 2.0);
    });

    test('uses the full device DPR once zoomed in for detail', () {
      expect(effectiveRenderDpi(3.0, 1.5), 3.0);
      expect(effectiveRenderDpi(3.5, 4.0), 3.5);
    });

    test('never renders below 1x on a low-DPI display', () {
      expect(effectiveRenderDpi(1.0, 1.0), 1.0);
    });
  });
}
