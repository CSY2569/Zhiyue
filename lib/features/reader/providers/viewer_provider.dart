import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/haptics.dart';
import 'package:rbwa/data/repositories/library_repository.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/reader/zoom_levels.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/src/rust/models/book.dart';
import 'package:rbwa/src/rust/models/progress.dart';

/// Which sidebar panel is open (FEATURES 3.4.4). The annotations panel
/// lists both text-layer marks and image-layer marks (FEATURES 4.5.1 / 5.5).
enum SidebarType { thumbnails, outline, annotations }

/// Display title for a reader sidebar, shared by the phone full-surface
/// overlay and the tablet floating panel.
extension SidebarTypeTitle on SidebarType {
  String get title => switch (this) {
        SidebarType.thumbnails => '缩略图',
        SidebarType.outline => '目录',
        SidebarType.annotations => '标注',
      };
}

/// Immutable snapshot of the reader's state (FEATURES §3).
class ViewerState {
  final Book? book;
  final int pageCount;
  final int currentPage; // 1-indexed for display; 0-indexed internally
  final double zoom; // 0.1–4.0, default 1.0 (100% = actual printed size)
  final ViewMode mode;
  final bool loading;
  final String? error;
  final SidebarType? openSidebar;
  /// Whether the current page should keep fitting the reading width. Set for a
  /// new book on a touch platform; cleared by a manual zoom or a mode switch.
  final bool fitToWidth;

  const ViewerState({
    this.book,
    this.pageCount = 0,
    this.currentPage = 1,
    this.zoom = kDefaultReaderZoom,
    this.mode = ViewMode.single,
    this.loading = true,
    this.error,
    this.openSidebar,
    this.fitToWidth = false,
  });

  ViewerState copyWith({
    Book? book,
    int? pageCount,
    int? currentPage,
    double? zoom,
    ViewMode? mode,
    bool? loading,
    String? error,
    SidebarType? openSidebar,
    bool? fitToWidth,
    bool clearSidebar = false,
  }) {
    return ViewerState(
      book: book ?? this.book,
      pageCount: pageCount ?? this.pageCount,
      currentPage: currentPage ?? this.currentPage,
      zoom: zoom ?? this.zoom,
      mode: mode ?? this.mode,
      loading: loading ?? this.loading,
      error: error ?? this.error,
      openSidebar: clearSidebar ? null : (openSidebar ?? this.openSidebar),
      fitToWidth: fitToWidth ?? this.fitToWidth,
    );
  }
}

/// Manages the reader's state: book loading, page navigation, zoom, view mode,
/// sidebar toggling, and debounced progress persistence (FEATURES 3.1-3.4).
class ViewerNotifier extends StateNotifier<ViewerState> {
  ViewerNotifier(this._ref) : super(const ViewerState());

  final Ref _ref;
  Timer? _saveDebounce;

  /// Monotonic token for [openBook]. Opening a book awaits several FFI calls;
  /// if the user backs out and opens another book meanwhile, an older chain
  /// can finish LAST and overwrite the newer book's state (title, page count,
  /// restored page) -- and, because the Rust document is global, leave the
  /// Dart state pointing at a different document than the one being rendered.
  /// Every await re-checks the token and the stale chain bails out.
  int _openSeq = 0;

  ReaderRepository get _readerRepo => _ref.read(readerRepositoryProvider);
  LibraryRepository get _libraryRepo => _ref.read(libraryRepositoryProvider);

  /// The latest reader-exit close. A same-path reopen must not race ahead of
  /// it: the Rust close is path-guarded against a stale close for a different
  /// book, but a late close for the SAME path would tear down the freshly
  /// reopened document, leaving every page stuck on its loading placeholder.
  Future<void> _pendingDocumentClose = Future<void>.value();

  /// Closes [storedPath] after the reader page leaves.
  ///
  /// The close is chained so several exits cannot overlap, and [openBook]
  /// awaits the chain before opening the next document.
  Future<void> closeDocument(String storedPath) {
    final repo = _readerRepo;
    final next = _pendingDocumentClose.then((_) async {
      try {
        await repo.closeBook(storedPath);
      } catch (_) {
        // Releasing the old document is best-effort. A failed close must not
        // block the next book from opening or surface from a disposed page.
      }
    });
    _pendingDocumentClose = next;
    return next;
  }

  /// Load the book, open its PDF, and restore saved progress (FEATURES 3.3.4).
  /// [jumpPage] (1-indexed) overrides the restored position -- the full-text
  /// search jump target (M6, 3.5.2).
  Future<void> openBook(int bookId, {int? jumpPage}) async {
    final seq = ++_openSeq;
    // A save scheduled for the previous book must not fire after this open
    // starts: if the restore below fails, the error state still holds a book,
    // and the timer would write that book's default zoom over its saved row.
    _saveDebounce?.cancel();
    _saveDebounce = null;
    state = const ViewerState().copyWith(loading: true);
    try {
      final book = await _libraryRepo.getBook(bookId);
      if (seq != _openSeq) return; // superseded by a newer open
      if (book == null) {
        state = const ViewerState().copyWith(
          loading: false,
          error: '书籍不存在',
        );
        return;
      }

      // Both PDFs and image books go through Rust open_book: it routes by
      // the stored book's type (pdfium vs image crate) and switches the
      // render pipeline. Skipping it for images left the previous PDF open,
      // so an image book rendered that PDF's first page (regression).
      await _pendingDocumentClose;
      if (seq != _openSeq) return;
      final result = await _readerRepo.openBook(book.storedPath);
      if (seq != _openSeq) return; // superseded: do not adopt this document
      if (result.error != null) {
        state = ViewerState(
          book: book,
          loading: false,
          error: result.error,
        );
        return;
      }
      final pageCount = result.pageCount;

      // Restore saved progress for the current display calibration. The
      // repository converts a legacy zoom once and never exposes the raw
      // stored value to the reader; a conversion error must abort the open
      // instead of showing a wrong zoom.
      final calibration = _ref.read(displayCalibrationProvider.notifier);
      await calibration.prepareForReader();
      if (seq != _openSeq) return;
      final restored = await _readerRepo.restoreProgress(
        bookId,
        _ref.read(displayCalibrationProvider).k,
      );
      if (seq != _openSeq) return;
      if (restored.error != null) {
        state = ViewerState(
          book: book,
          pageCount: pageCount,
          loading: false,
          error: '恢复阅读进度失败：${restored.error}',
        );
        return;
      }
      final progress = restored.progress;
      if (seq != _openSeq) return;
      final requested = jumpPage ?? progress?.page ?? 1;
      state = ViewerState(
        book: book,
        pageCount: pageCount,
        // clamp(1, 0) throws (lower > upper) for a 0-page document; such a
        // book must still open so the reader can show its empty state.
        currentPage: pageCount > 0
            ? requested.clamp(1, pageCount)
            : 1,
        zoom: progress?.zoom ?? kDefaultReaderZoom,
        mode: progress?.viewMode ?? ViewMode.single,
        loading: false,
        fitToWidth:
            PlatformHost.current.touch && progress == null && pageCount > 0,
      );
      if (jumpPage != null) {
        // A jump is a real position change: persist it like a page flip.
        _scheduleSave();
      }
    } catch (e) {
      if (seq != _openSeq) return;
      state = const ViewerState().copyWith(
        loading: false,
        error: '打开书籍失败: $e',
      );
    }
  }

  void setZoom(double z) {
    final clamped = z.clamp(kMinReaderZoom, kMaxReaderZoom);
    state = state.copyWith(zoom: clamped, fitToWidth: false);
    _scheduleSave();
  }

  /// Applies a computed width-fit without counting as a manual zoom and
  /// without scheduling a progress write.
  void applyFitWidth(double z) {
    if (!state.fitToWidth) return;
    final clamped = z.clamp(kMinReaderZoom, kMaxReaderZoom).toDouble();
    if ((state.zoom - clamped).abs() < 1e-6) return;
    state = state.copyWith(zoom: clamped);
  }

  void zoomIn() => setZoom(state.zoom + kReaderZoomStep);
  void zoomOut() => setZoom(state.zoom - kReaderZoomStep);
  void resetZoom() => setZoom(kDefaultReaderZoom);

  void setPage(int page) {
    // clamp(1, 0) throws for a 0-page document (lower > upper).
    if (state.pageCount <= 0) return;
    final clamped = page.clamp(1, state.pageCount);
    state = state.copyWith(currentPage: clamped);
    _scheduleSave();
  }

  void nextPage() {
    final step = state.mode == ViewMode.doublePage ? 2 : 1;
    final before = state.currentPage;
    setPage(state.currentPage + step);
    // Only click when the page actually changed (no feedback at the end).
    if (state.currentPage != before) Haptics.tap();
  }

  void prevPage() {
    final step = state.mode == ViewMode.doublePage ? 2 : 1;
    final before = state.currentPage;
    setPage(state.currentPage - step);
    if (state.currentPage != before) Haptics.tap();
  }

  void setMode(ViewMode mode) {
    state = state.copyWith(
      mode: mode,
      fitToWidth: mode == ViewMode.single && state.fitToWidth,
    );
    _scheduleSave();
  }

  void toggleSidebar(SidebarType type) {
    if (state.openSidebar == type) {
      state = state.copyWith(clearSidebar: true);
    } else {
      state = state.copyWith(openSidebar: type);
    }
  }

  /// Debounced progress persistence (FEATURES 3.3.4: 800ms).
  void _scheduleSave() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 800), _saveProgress);
  }

  Future<void> _saveProgress() async {
    if (state.book == null || state.loading || state.error != null) return;
    try {
      await _readerRepo.saveProgress(
        state.book!.id,
        state.currentPage,
        state.zoom,
        // The generated enum's member names are the persisted values
        // ('single' / 'double_scroll' / 'double_page').
        state.mode.name,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    super.dispose();
  }
}

/// Provider for the reader's state. Created per-book (family) so navigating
/// between books gets a fresh state.
final viewerProvider =
    StateNotifierProvider<ViewerNotifier, ViewerState>((ref) {
  return ViewerNotifier(ref);
});
