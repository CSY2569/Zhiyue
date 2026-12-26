import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/lru_cache.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/reader/providers/image_decoder.dart';

/// Cache key: (bookId, page, renderZoom, dpiScale). Pages are 0-indexed.
/// The DPI/render scale is part of the key: moving the window to a monitor
/// with a different device pixel ratio must not reuse a bitmap rendered for
/// the previous DPR.
typedef _CacheKey = ({
  int bookId,
  int page,
  double renderZoom,
  double dpiScale,
});

/// Render tier cap used when the caller does not pass a calibrated maximum.
const double _defaultMaxRenderZoom = 4.0;

/// A decoded page bitmap plus the page's true point size reported by Rust.
///
/// [image]'s pixel dimensions are only the rendered bitmap (the pixel cap may
/// have shrunk it); [pageWidth] / [pageHeight] are the true page geometry
/// used for display, placeholders, scroll stride, and sharpening.
class CachedPageBitmap {
  const CachedPageBitmap({
    required this.image,
    required this.pageWidth,
    required this.pageHeight,
  });

  final ui.Image image;
  final double pageWidth;
  final double pageHeight;
}

/// LRU bitmap cache for rendered PDF pages (TECH_ROADMAP §3.1).
///
/// Pages are rendered at a resolution that follows the user zoom, quantized
/// UP to 0.5 steps (0.5x / 1.0x / 1.5x / 2.0x / ... / 4.0x): zooming in
/// re-renders at a higher resolution so the page stays sharp (FEATURES 3.6.2
/// "页面高 DPI canvas 渲染 + 文本层，缩放不模糊"), zooming out keeps the
/// coarser tier. The calibrated upper bound wins: when it is not on the 0.5
/// grid, the top tier is that bound itself rather than the next half step.
///
/// Rounding UP matters: the old nearest-tier rounding rendered the default
/// 1.2x zoom at 1.0x and then immediately re-rendered at 1.5x to become
/// sharp ("stage-2 sharpen"). Every page therefore paid TWO full pdfium
/// renders plus two RGBA decodes on first view -- the single largest source
/// of page-flip jank. Ceiling puts the first render at the final tier. Eviction is bounded by BOTH an entry count and a byte budget:
/// decoded bitmaps are the app's largest allocation and a phone has far less
/// headroom than a desktop (the budget is chosen per platform).
///
/// Evicted images are NOT disposed here: a `_PageItem` may still be painting
/// the image it received (the list keeps a few items alive, and the item's own
/// state holds the strong reference), and disposing a `ui.Image` under a live
/// `RawImage` throws. Dropping the cache reference is enough -- the engine
/// releases the pixels once the last widget stops referencing it.
class BitmapCache {
  BitmapCache(this._repo, {int? byteBudget})
      : _cache = LruCache<_CacheKey, CachedPageBitmap>(
          maxEntries: _maxEntries,
          maxBytes: byteBudget ?? defaultByteBudget(),
          sizeOf: (_, page) => page.image.width * page.image.height * 4,
        );

  final ReaderRepository _repo;
  final LruCache<_CacheKey, CachedPageBitmap> _cache;

  /// Decoded-page memory budget. Mobile gets a smaller window than desktop:
  /// the same ~9MB A4 bitmap competes with the OCR models' working set there.
  static int defaultByteBudget() =>
      (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)
          ? 96 * 1024 * 1024
          : 192 * 1024 * 1024;
  // In-flight renders keyed by the same cache key. Two callers requesting the
  // same page/tier before the first finishes share one Rust render (the
  // ListView re-layout from the scroll-alignment fix can otherwise fan out
  // many `_PageItem` loads for the same page at once).
  final Map<_CacheKey, Future<CachedPageBitmap?>> _pending = {};

  static const int _maxEntries = 20;
  static const double _minZoom = 0.5;

  /// Renders are serialized (pdfium has one global lock anyway) through a
  /// priority queue so a burst of cacheExtent neighbours can never delay the
  /// page the reader is actually looking at. Lower priority number wins.
  final List<_QueuedRender> _queue = [];
  int _queueSeq = 0;
  bool _rendering = false;

  /// Drops cached pages to free memory under system pressure.
  ///
  /// [keepPage] (0-indexed) is retained -- the page on screen must not blink
  /// out mid-scroll; everything else is released. Returns how many entries
  /// were dropped.
  int trim({int? keepPage}) {
    final before = _cache.length;
    _cache.removeWhere((key, _) => key.page != keepPage);
    return before - _cache.length;
  }

  /// Number of cached pages and their accounted bytes (diagnostics/tests).
  int get length => _cache.length;
  int get bytes => _cache.bytes;

  /// Quantizes a zoom factor UP to a 0.5 step within [0.5, maxZoom]
  /// ([maxZoom] defaults to 4.0). A non-finite or below-floor [maxZoom] uses
  /// the 0.5 floor. Callers that need physical 400% pass the calibrated
  /// maximum from `readerMaxRenderScaleProvider`.
  /// Multiple zooms sharing a tier reuse the same cached bitmap, and the
  /// bitmap is never smaller than the display needs (so the sharpen pass is
  /// a no-op for the common case).
  static double quantizeZoom(
    double zoom, {
    double maxZoom = _defaultMaxRenderZoom,
  }) {
    final q = (zoom * 2).ceil() / 2;
    // A calibration can produce a max below the 0.5 floor (e.g. lppi ~ 6 gives
    // 4.0 * k < 0.5), and an invalid calibration could make it non-finite.
    // `clamp` throws when lowerLimit > upperLimit, so keep the upper bound at
    // least the floor and stay on the lowest tier instead.
    final upper = maxZoom.isFinite && maxZoom >= _minZoom ? maxZoom : _minZoom;
    return q.clamp(_minZoom, upper);
  }

  /// Returns the cached image for the page, or renders + caches it.
  /// `zoom` is the user zoom; the tier is quantized internally. `dpiScale`
  /// is the device pixel ratio for high-DPI output. Concurrent calls for the
  /// same key share a single in-flight render. [maxZoom] bounds the tier
  /// (default 4.0); pass the calibrated maximum where physical 400% is
  /// possible.
  Future<CachedPageBitmap?> getOrFetch({
    required int bookId,
    required int page,
    required double zoom,
    required double dpiScale,
    double maxZoom = _defaultMaxRenderZoom,
    int priority = 1,
  }) async {
    final renderZoom = quantizeZoom(zoom, maxZoom: maxZoom);
    final key = (
      bookId: bookId,
      page: page,
      renderZoom: renderZoom,
      dpiScale: dpiScale,
    );

    // Cache hit: refreshes recency.
    final cached = _cache.get(key);
    if (cached != null) return cached;

    // Miss: deduplicate concurrent renders of the same key. A second caller
    // awaiting the same future sees the same result (and the cache populated
    // by the first), so it never fires its own renderPage.
    final pending = _pending[key];
    if (pending != null) {
      // The page may have become visible after the neighbour request went
      // out: promote the queued job so it runs next.
      _promote(key, priority);
      return pending;
    }

    final future = _enqueue(key, priority, () => _render(key, bookId, page, renderZoom, dpiScale));
    _pending[key] = future;
    try {
      return await future;
    } finally {
      _pending.remove(key);
      _jobs.remove(key);
    }
  }

  final Map<_CacheKey, _QueuedRender> _jobs = {};

  /// Queues one render and returns its result. Only one render runs at a
  /// time; the next one is chosen by priority, then FIFO.
  Future<CachedPageBitmap?> _enqueue(
    _CacheKey key,
    int priority,
    Future<CachedPageBitmap?> Function() task,
  ) {
    final completer = Completer<CachedPageBitmap?>();
    final job = _QueuedRender(priority, _queueSeq++, () async {
      try {
        completer.complete(await task());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    _jobs[key] = job;
    _queue.add(job);
    _pump();
    return completer.future;
  }

  /// Raises a queued job's priority (no-op when it already runs / is done).
  void _promote(_CacheKey key, int priority) {
    final job = _jobs[key];
    if (job == null) return;
    if (priority < job.priority) job.priority = priority;
  }

  void _pump() {
    if (_rendering) return;
    if (_queue.isEmpty) return;
    _queue.sort((a, b) =>
        a.priority != b.priority ? a.priority - b.priority : a.seq - b.seq);
    final next = _queue.removeAt(0);
    _rendering = true;
    next.run().whenComplete(() {
      _rendering = false;
      _pump();
    });
  }

  Future<CachedPageBitmap?> _render(
    _CacheKey key,
    int bookId,
    int page,
    double renderZoom,
    double dpiScale,
  ) async {
    // Miss: render in Rust and decode.
    try {
      final result =
          await _repo.renderPage(bookId, page, renderZoom, dpiScale);
      if (result.error != null || result.rgba.isEmpty) return null;
      // The page's true size comes from the renderer, never from the bitmap:
      // a pixel-cap clamp only affects how sharp the bitmap is.
      if (!(result.pageWidth > 0) || !(result.pageHeight > 0)) return null;

      final image =
          await decodeRgbaImage(result.width, result.height, result.rgba);
      if (image == null) return null;

      final cached = CachedPageBitmap(
        image: image,
        pageWidth: result.pageWidth,
        pageHeight: result.pageHeight,
      );
      _cache.put(key, cached);
      return cached;
    } catch (_) {
      return null;
    }
  }
}

/// One queued render: [priority] 0 = visible page, 1 = neighbour / thumb.
class _QueuedRender {
  _QueuedRender(this.priority, this.seq, this.run);

  int priority;
  final int seq;
  final Future<void> Function() run;
}

/// Riverpod provider for the singleton [BitmapCache].
final bitmapCacheProvider = Provider<BitmapCache>((ref) {
  return BitmapCache(ref.read(readerRepositoryProvider));
});
