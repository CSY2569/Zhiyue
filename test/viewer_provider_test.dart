import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/library_repository.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/zoom_levels.dart';
import 'package:rbwa/platform/display_metrics.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/src/rust/api.dart' as rust;
import 'package:rbwa/src/rust/models/book.dart';
import 'package:rbwa/src/rust/models/progress.dart';

import 'helpers/display_calibration.dart';
import 'helpers/fake_library_repo.dart';
import 'helpers/fake_reader_repo.dart';

/// Fake reader repository: records openBook calls, returns a 1-page doc.
FakeReaderRepository _reader() => FakeReaderRepository(
      openBookResult:
          const rust.OpenBookResult(pageCount: 1, hasOutline: false, error: null),
    );

Book _book(BookType type) => Book(
      id: 1,
      title: type == BookType.image ? '图片' : '文档',
      originalPath: '/src',
      storedPath: type == BookType.image ? '/data/img.png' : '/data/doc.pdf',
      fileType: type,
      pageCount: type == BookType.image ? 1 : 3,
      coverPath: null,
      favorite: false,
      categoryId: null,
      lastOpenedAt: null,
      importedAt: 'now',
    );

void main() {
  test('opening an image book calls Rust open_book (regression: it used to '
      'skip it, leaving the previous PDF open and rendering its page 1)',
      () async {
    final reader = _reader();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.image))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    await notifier.openBook(1);

    // The image book must go through the Rust open pipeline (which routes
    // to the image decoder and switches the render flag).
    expect(reader.opened, ['/data/img.png']);
    final state = container.read(viewerProvider);
    expect(state.book?.fileType, BookType.image);
    expect(state.pageCount, 1);
    expect(state.error, isNull);
  });

  test('opening a PDF book calls Rust open_book too', () async {
    final reader = _reader();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    await notifier.openBook(1);
    expect(reader.opened, ['/data/doc.pdf']);
    expect(container.read(viewerProvider).error, isNull);
  });

  test('a 0-page document opens instead of throwing on clamp', () async {
    // clamp(1, 0) throws (lower > upper); the book must still open so the
    // reader can show its own "无页面" state rather than an error banner.
    final reader = FakeReaderRepository(
      openBookResult:
          const rust.OpenBookResult(pageCount: 0, hasOutline: false, error: null),
    );
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    await container.read(viewerProvider.notifier).openBook(1);
    final state = container.read(viewerProvider);
    expect(state.error, isNull);
    expect(state.pageCount, 0);
    expect(state.loading, isFalse);

    // Page mutations must be no-ops, not throws.
    expect(() => container.read(viewerProvider.notifier).setPage(3),
        returnsNormally);
    expect(container.read(viewerProvider).currentPage, 1);
  });

  test('a superseded openBook never overwrites the newer book', () async {
    // Book 1 renders SLOWLY; opening book 2 finishes first. Book 1's chain
    // then resumes and must bail out instead of adopting its state.
    final slow = _SlowReaderRepository();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(slow),
      libraryRepositoryProvider.overrideWithValue(_PerIdLibrary()),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    final first = notifier.openBook(1);
    final second = notifier.openBook(2);
    await second;
    slow.release();
    await first;

    final state = container.read(viewerProvider);
    expect(state.book?.id, 2);
    expect(state.pageCount, slow.pageCountFor(2));
    expect(state.error, isNull);
  });

  test('new books default to 100% and reset returns to 100%', () {
    final container = ProviderContainer(
      overrides: [seededDisplayCalibration()],
    );
    addTearDown(container.dispose);
    final n = container.read(viewerProvider.notifier);
    expect(const ViewerState().zoom, 1.0);
    n.setZoom(2.4);
    n.resetZoom();
    expect(container.read(viewerProvider).zoom, 1.0);
  });

  test('zoom is clamped to 10%–400%', () {
    final container = ProviderContainer(
      overrides: [seededDisplayCalibration()],
    );
    addTearDown(container.dispose);
    final n = container.read(viewerProvider.notifier);
    n.setZoom(0.01);
    expect(container.read(viewerProvider).zoom, 0.1);
    n.setZoom(99);
    expect(container.read(viewerProvider).zoom, 4.0);
  });

  test('a new book on a touch platform starts fit-to-width mode', () async {
    PlatformHost.install(const _TouchHost());
    addTearDown(() => PlatformHost.install(const _MouseHost()));
    final reader = _reader();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    await container.read(viewerProvider.notifier).openBook(1);
    expect(container.read(viewerProvider).fitToWidth, isTrue);
  });

  test('saved progress does not enter fit-to-width mode', () async {
    PlatformHost.install(const _TouchHost());
    addTearDown(() => PlatformHost.install(const _MouseHost()));
    final reader = FakeReaderRepository(
      openBookResult: const rust.OpenBookResult(
        pageCount: 1,
        hasOutline: false,
        error: null,
      ),
      progress: ReadingProgress(
        bookId: 1,
        page: 1,
        zoom: 1.3,
        viewMode: ViewMode.single,
        updatedAt: 'now',
      ),
    );
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    await container.read(viewerProvider.notifier).openBook(1);
    final state = container.read(viewerProvider);
    expect(state.fitToWidth, isFalse);
    expect(state.zoom, 1.3);
  });

  test('fit mode applies without saving and exits on manual zoom', () async {
    PlatformHost.install(const _TouchHost());
    addTearDown(() => PlatformHost.install(const _MouseHost()));
    final reader = _reader();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    await notifier.openBook(1);
    notifier.applyFitWidth(0.6);
    expect(container.read(viewerProvider).fitToWidth, isTrue);
    expect(container.read(viewerProvider).zoom, closeTo(0.6, 1e-9));
    await Future<void>.delayed(const Duration(milliseconds: 900));
    expect(reader.saves, isEmpty);

    notifier.setZoom(1.2);
    expect(container.read(viewerProvider).fitToWidth, isFalse);
    expect(container.read(viewerProvider).zoom, closeTo(1.2, 1e-9));
  });

  test('switching away from single mode exits fit mode', () async {
    PlatformHost.install(const _TouchHost());
    addTearDown(() => PlatformHost.install(const _MouseHost()));
    final reader = _reader();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    await notifier.openBook(1);
    notifier.setMode(ViewMode.doubleScroll);
    expect(container.read(viewerProvider).fitToWidth, isFalse);
  });

  test('openBook passes the current effective K to restoreProgress', () async {
    final reader = _reader();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.5),
    ]);
    addTearDown(container.dispose);
    await container.read(viewerProvider.notifier).openBook(1);
    expect(reader.restoreCalls.single.scaleFactor, closeTo(1.5, 1e-9));
  });

  test('openBook refreshes a changed K before restoring progress', () async {
    final reader = _reader();
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(
        id: 'a',
        logicalWidth: 2560,
        logicalHeight: 1440,
        physicalWidthMm: 600,
        physicalHeightMm: 340,
      ),
    );
    final container = ProviderContainer(overrides: [
      monitorMetricsSourceProvider.overrideWithValue(source),
      displayCalibrationStoreProvider.overrideWithValue(
        FakeDisplayCalibrationStore(),
      ),
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
    ]);
    addTearDown(container.dispose);
    final calibration = container.read(displayCalibrationProvider.notifier);
    await calibration.initialize();
    final firstK = container.read(displayCalibrationProvider).k;

    source.metrics = const MonitorMetrics(
      id: 'b',
      logicalWidth: 1920,
      logicalHeight: 1080,
      physicalWidthMm: 600,
      physicalHeightMm: 340,
    );
    await container.read(viewerProvider.notifier).openBook(1);

    final movedK = container.read(displayCalibrationProvider).k;
    expect(movedK, isNot(closeTo(firstK, 1e-6)));
    expect(reader.restoreCalls.single.scaleFactor, closeTo(movedK, 1e-9));
  });

  test('a progress restore error aborts opening', () async {
    final reader = _reader()
      ..restoreResult = const rust.RestoreProgressResult(
        progress: null,
        error: 'boom',
      );
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.5),
    ]);
    addTearDown(container.dispose);
    await container.read(viewerProvider.notifier).openBook(1);
    expect(container.read(viewerProvider).error, contains('恢复阅读进度失败'));
  });

  test('opening another book cancels a pending progress save', () async {
    // Book 1 schedules the 800ms debounced save; opening book 2 then fails
    // progress restore. The error state still has a book, so a leftover timer
    // would write default zoom with zoom_basis=2 over the legacy row.
    final reader = FakeReaderRepository(
      openBookResult: const rust.OpenBookResult(
        pageCount: 3,
        hasOutline: false,
        error: null,
      ),
    );
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider.overrideWithValue(_PerIdLibrary()),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    await notifier.openBook(1);
    notifier.setPage(2); // schedules the 800ms save
    reader.restoreResult = const rust.RestoreProgressResult(
      progress: null,
      error: 'boom',
    );
    await notifier.openBook(2);
    expect(container.read(viewerProvider).error, contains('恢复阅读进度失败'));
    expect(container.read(viewerProvider).loading, isFalse);

    await Future<void>.delayed(const Duration(milliseconds: 1000));
    expect(reader.saves, isEmpty,
        reason: 'the previous book\'s debounced save must not fire after open');
  });

  test('an error state never schedules a progress save', () async {
    final reader = _reader()
      ..restoreResult = const rust.RestoreProgressResult(
        progress: null,
        error: 'boom',
      );
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    await notifier.openBook(1);
    expect(container.read(viewerProvider).error, isNotNull);
    // A mutation while the restore error is shown still schedules a save;
    // the save itself must skip the error/loading state.
    notifier.setPage(2);
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    expect(reader.saves, isEmpty);
  });

  test('restored progress uses the converted zoom', () async {
    final reader = FakeReaderRepository(
      openBookResult: const rust.OpenBookResult(
        pageCount: 3,
        hasOutline: false,
        error: null,
      ),
    )
      ..restoreResult = rust.RestoreProgressResult(
        progress: ReadingProgress(
          bookId: 1,
          page: 2,
          zoom: 1.75,
          viewMode: ViewMode.doublePage,
          updatedAt: 'now',
        ),
        error: null,
      );
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.5),
    ]);
    addTearDown(container.dispose);
    await container.read(viewerProvider.notifier).openBook(1);
    final state = container.read(viewerProvider);
    expect(state.currentPage, 2);
    expect(state.zoom, 1.75);
    expect(state.mode, ViewMode.doublePage);
  });

  test('no saved progress opens at 100%', () async {
    final reader = _reader();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.5),
    ]);
    addTearDown(container.dispose);
    await container.read(viewerProvider.notifier).openBook(1);
    expect(container.read(viewerProvider).zoom, 1.0);
  });

  test('double-tap zoom toggles 100% and 200%', () {
    expect(doubleTapReaderZoom(1.0), 2.0);
    expect(doubleTapReaderZoom(1.5), 2.0);
    expect(doubleTapReaderZoom(1.6), 1.0);
    expect(doubleTapReaderZoom(4.0), 1.0);
  });

  test('opening the same book waits for the previous close', () async {
    final reader = _BlockingCloseReaderRepository();
    final container = ProviderContainer(overrides: [
      readerRepositoryProvider.overrideWithValue(reader),
      libraryRepositoryProvider
          .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
      seededDisplayCalibration(k: 1.0),
    ]);
    addTearDown(container.dispose);

    final notifier = container.read(viewerProvider.notifier);
    await notifier.openBook(1);
    expect(reader.opened, ['/data/doc.pdf']);

    // A closing reader's dispose starts this close as it leaves the route.
    // The next open of the same path must not race ahead of it.
    final close = notifier.closeDocument('/data/doc.pdf');
    final reopen = notifier.openBook(1);
    await Future<void>.delayed(Duration.zero);
    expect(
      reader.opened,
      ['/data/doc.pdf'],
      reason: 'open must not start while the previous document is closing',
    );

    reader.closeGate.complete();
    await reopen;
    await close;

    expect(reader.opened, ['/data/doc.pdf', '/data/doc.pdf']);
    expect(reader.events, [
      'open:/data/doc.pdf',
      'close-start:/data/doc.pdf',
      'close-done:/data/doc.pdf',
      'open:/data/doc.pdf',
    ]);
    expect(container.read(viewerProvider).book?.id, 1);
    expect(container.read(viewerProvider).pageCount, 3);
  });
}

/// A host that reports touch input, without any platform channels.
class _TouchHost extends PlatformHost {
  const _TouchHost();

  @override
  bool get touch => true;
}

/// A host that reports a mouse + keyboard.
class _MouseHost extends PlatformHost {
  const _MouseHost();

  @override
  bool get touch => false;
}

/// Returns a distinct book per id, so a superseded chain is detectable.
class _PerIdLibrary extends LibraryRepository {
  @override
  Future<Book?> getBook(int id) async => Book(
        id: id,
        title: '书 $id',
        originalPath: '/src$id',
        storedPath: '/data/doc$id.pdf',
        fileType: BookType.pdf,
        pageCount: 3,
        coverPath: null,
        favorite: false,
        categoryId: null,
        lastOpenedAt: null,
        importedAt: 'now',
      );
}

/// Reader fake that holds the open of book 1 (path `/data/doc1.pdf`) until
/// the test releases it.
class _SlowReaderRepository extends FakeReaderRepository {
  _SlowReaderRepository()
      : super(
          openBookResult: const rust.OpenBookResult(
            pageCount: 3,
            hasOutline: false,
            error: null,
          ),
        );

  final _gate = Completer<void>();

  void release() {
    if (!_gate.isCompleted) _gate.complete();
  }

  int pageCountFor(int bookId) => 3;

  @override
  Future<rust.OpenBookResult> openBook(String storedPath) async {
    if (storedPath == '/data/doc1.pdf') await _gate.future;
    return super.openBook(storedPath);
  }
}

/// Reader fake whose close stays in flight until the test releases it.
class _BlockingCloseReaderRepository extends FakeReaderRepository {
  _BlockingCloseReaderRepository()
      : super(
          openBookResult: const rust.OpenBookResult(
            pageCount: 3,
            hasOutline: false,
            error: null,
          ),
        );

  final closeGate = Completer<void>();
  final events = <String>[];

  @override
  Future<rust.OpenBookResult> openBook(String storedPath) async {
    events.add('open:$storedPath');
    return super.openBook(storedPath);
  }

  @override
  Future<void> closeBook(String storedPath) async {
    events.add('close-start:$storedPath');
    await closeGate.future;
    events.add('close-done:$storedPath');
  }
}
