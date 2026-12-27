import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:go_router/go_router.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/core/widgets/empty_state.dart';
import 'package:rbwa/core/widgets/loading_state.dart';
import 'package:rbwa/core/widgets/panel_resize_handle.dart';
import 'package:rbwa/core/navigation.dart';
import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/ai/widgets/ai_panel_side.dart';
import 'package:rbwa/features/ai/widgets/result_card.dart';
import 'package:rbwa/features/annotation/export_actions.dart';
import 'package:rbwa/features/annotation/providers/image_mark_provider.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/annotation/widgets/floating_toolbar.dart';
import 'package:rbwa/features/annotation/widgets/note_composer.dart';
import 'package:rbwa/features/annotation/widgets/note_popup.dart';
import 'package:rbwa/features/bilingual/providers/translated_bitmap_cache.dart';
import 'package:rbwa/features/bilingual/providers/page_translation_provider.dart';
import 'package:rbwa/features/reader/providers/bitmap_cache.dart';
import 'package:rbwa/features/reader/providers/reader_chrome_autohide.dart';
import 'package:rbwa/features/reader/providers/panel_layout.dart';
import 'package:rbwa/features/reader/providers/reader_tap_provider.dart';
import 'package:rbwa/features/reader/providers/thumbnail_cache.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/zoom_levels.dart';
import 'package:rbwa/features/reader/widgets/overlay_panel.dart';
import 'package:rbwa/features/reader/widgets/pdf_page_scroll.dart';
import 'package:rbwa/features/reader/widgets/reader_dock_panel.dart';
import 'package:rbwa/features/reader/widgets/tablet_reader_chrome.dart';
import 'package:rbwa/features/reader/widgets/sidebars/notes_rail.dart';
import 'package:rbwa/features/reader/widgets/sidebars/outline_tree.dart';
import 'package:rbwa/features/reader/widgets/sidebars/thumbnail_rail.dart';
import 'package:rbwa/features/search/providers/search_providers.dart';
import 'package:rbwa/src/rust/models/progress.dart' show ViewMode;

enum _TabletPanelSide { left, right }

/// A keyed panel child handed to [AnimatedSwitcher]. It carries the edge so
/// the transition can slide the panel in from the correct side.
class _TabletPanelTransition extends StatelessWidget {
  const _TabletPanelTransition({
    super.key,
    required this.side,
    required this.child,
  });

  final _TabletPanelSide side;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Reader page (FEATURES §3 + §4 + §6).
///
/// Hosts the [ReaderToolbar], the optional sidebars (thumbnails / outline /
/// annotations), the [PdfPageScroll] rendering area, the AI side panel, and
/// the floating selection UI (toolbar / note composer / note popup) plus the
/// AI result card, all driven by providers. On init it opens the book via the
/// [ViewerNotifier] and restores saved progress.
class ReaderPage extends ConsumerStatefulWidget {
  const ReaderPage({super.key, required this.bookId});

  final int bookId;

  @override
  ConsumerState<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends ConsumerState<ReaderPage>
    with WidgetsBindingObserver {
  final _toolbarController = OverlayPortalController();
  final _composerController = OverlayPortalController();
  final _noteController = OverlayPortalController();
  final _aiCardController = OverlayPortalController();
  late final ProviderSubscription _selectionSub;
  late final ProviderSubscription _viewerSub;
  late final ProviderSubscription _aiSub;
  late final ProviderSubscription _tapSub;
  late final ProviderSubscription _aiPanelSub;
  late final ProviderSubscription _sidebarSub;
  late final ProviderSubscription _bookPathSub;
  late final ViewerNotifier _viewerNotifier;

  // Captured in initState: Riverpod 2.x marks `ref` disposed BEFORE
  // State.dispose runs, so the reader-exit release holds its own references
  // to the (root-provider) caches and repository instead of reading them in
  // dispose.
  late final BitmapCache _bitmapCache;
  late final ThumbnailCache _thumbnailCache;
  late final TranslatedBitmapCache _translatedCache;
  late final ReaderRepository _readerRepo;

  // Stored path of the open book, tracked for the path-guarded close on exit.
  String? _openStoredPath;

  /// True until this page's own post-frame open has been kicked off. Without
  /// it the first build would use the previous reader's still-loaded state and
  /// create page widgets whose render requests race ahead of `open_book`.
  bool _opening = true;

  bool _sidebarCollapseNotified = false;

  /// Phone bilingual mode: which pane the segmented switch shows. Translation
  /// first (the user just opened 对照), original one tap away.
  bool _mobileShowTranslation = true;

  /// Reader-bar visibility: on touch platforms a middle tap hides the bars so
  /// the whole screen shows content. The host renders the bars and watches
  /// this notifier; desktop ignores it.
  final ValueNotifier<bool> _chromeVisible = ValueNotifier<bool>(true);

  /// Tablet top-chrome visibility. The tablet branch owns its title bar and
  /// toolbar, so it cannot use the phone bars' notifier.
  final ValueNotifier<bool> _tabletChromeVisible = ValueNotifier<bool>(true);

  Timer? _autoHideTicker;
  Duration _autoHideIdle = Duration.zero;
  int _activePointers = 0;
  bool _scrollActive = false;
  bool _appPaused = false;
  bool _lastTabletLayout = false;
  bool _autoHideSyncScheduled = false;

  static const Duration _autoHideDelay = Duration(seconds: 3);
  static const Duration _autoHideTick = Duration(milliseconds: 250);

  /// Set once the compact-width downgrade has run, so the post-frame callback
  /// does not reschedule on every build.
  bool _downgradedToSingle = false;

  /// Layout is phone-shaped: a touch platform on a narrow screen. Distinct
  /// from `isCompactWidth` alone -- a narrow desktop window keeps the desktop
  /// chrome.
  bool _compactPhone(BuildContext context) =>
      PlatformHost.current.touch &&
      isCompactWidth(MediaQuery.sizeOf(context).width);

  /// Two pages side by side do not fit a phone (each would be ~170dp wide).
  /// Progress restored from a tablet/desktop session can carry a double-page
  /// mode, so a phone silently falls back to single page.
  void _downgradeModeForPhone() {
    if (_downgradedToSingle) return;
    if (ref.read(viewerProvider).mode == ViewMode.single) {
      _downgradedToSingle = true;
      return;
    }
    _downgradedToSingle = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(viewerProvider.notifier).setMode(ViewMode.single);
    });
  }

  @override
  void initState() {
    super.initState();
    _bitmapCache = ref.read(bitmapCacheProvider);
    _thumbnailCache = ref.read(thumbnailCacheProvider.notifier);
    _translatedCache = ref.read(translatedBitmapCacheProvider);
    _readerRepo = ref.read(readerRepositoryProvider);
    _viewerNotifier = ref.read(viewerProvider.notifier);
    _bookPathSub = ref.listenManual<String?>(
      viewerProvider.select((s) => s.book?.storedPath),
      (prev, next) => _openStoredPath = next,
    );
    WidgetsBinding.instance.addObserver(this);
    _aiPanelSub = ref.listenManual(aiProvider.select((s) => s.aiPanelOpen), (
      prev,
      next,
    ) {
      if (!next || !mounted || !_isTabletLayoutNow) return;
      final sidebar = ref.read(viewerProvider).openSidebar;
      if (sidebar != null) {
        ref.read(viewerProvider.notifier).toggleSidebar(sidebar);
      }
      _showTabletChrome();
    });
    _sidebarSub = ref.listenManual(viewerProvider.select((s) => s.openSidebar), (
      prev,
      next,
    ) {
      if (next == null || !mounted || !_isTabletLayoutNow) return;
      if (ref.read(aiProvider).aiPanelOpen) {
        ref.read(aiProvider.notifier).togglePanel();
      }
      _showTabletChrome();
    });
    // Open the book on first build. Use post-frame to avoid provider
    // mutation during the build phase. A pending full-text search jump
    // (M6, 3.5.2) overrides the restored progress position.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final jump = ref.read(searchHitProvider);
      if (jump != null && jump.bookId == widget.bookId) {
        ref
            .read(viewerProvider.notifier)
            .openBook(widget.bookId, jumpPage: jump.page + 1);
      } else {
        ref.read(viewerProvider.notifier).openBook(widget.bookId);
      }
      setState(() => _opening = false);
      if (_isTabletLayoutNow && ref.read(aiProvider).aiPanelOpen) {
        ref.read(aiProvider.notifier).togglePanel();
      }
    });

    // Selection state drives the floating overlays (FEATURES 4.2/4.4).
    _selectionSub = ref.listenManual(selectionProvider, (prev, next) {
      _setVisible(
        _toolbarController,
        next.selection != null &&
            next.toolbarAnchor != null &&
            next.composerPos == null,
      );
      _setVisible(_composerController, next.composerPos != null);
      _setVisible(_noteController, next.noteTargetId != null);
    });

    // The AI result card shows from action start until the user closes or
    // expands it (FEATURES 6.4.1); it survives stream completion.
    _aiSub = ref.listenManual(
      aiProvider.select((s) => s.cardVisible),
      (prev, next) => _setVisible(_aiCardController, next),
    );

    // Book / zoom / mode / page changes invalidate the current selection
    // (its screen anchor no longer matches the content). A book change also
    // follows the per-book conversation window in the AI panel (6.5.4).
    _viewerSub = ref.listenManual(
      viewerProvider.select((s) => (s.book?.id, s.zoom, s.mode, s.currentPage)),
      (prev, next) {
        if (prev != next) {
          _autoHideIdle = Duration.zero;
          ref.read(selectionProvider.notifier).clear();
          if (prev.$1 != next.$1) {
            ref.read(aiProvider.notifier).selectWindowForBook(next.$1);
          }
        }
      },
    );

    // Touch taps on the page (reported by the selection layer) drive the
    // phone reading gestures: edge taps flip the page, a middle tap toggles
    // the chrome. Ignored on desktop, where a tap is just a tap.
    _tapSub = ref.listenManual(readerTapProvider, (prev, next) {
      if (next == null || prev?.seq == next.seq) return;
      if (!mounted || !PlatformHost.current.touch) return;
      _handleReaderTap(next.zone);
    });

    // Platform reading mode (full-screen / keep-awake on touch devices).
    PlatformHost.current.readerEntered();

    // The bilingual-reading queue subscription was removed together with the
    // built-in translation pipeline; the engine integration will add
    // its own task wiring.
  }

  /// Phone edge / middle taps.
  void _handleReaderTap(ReaderTapZone zone) {
    if (_isTabletLayoutNow) _autoHideIdle = Duration.zero;
    switch (zone) {
      case ReaderTapZone.leftEdge:
        ref.read(viewerProvider.notifier).prevPage();
      case ReaderTapZone.rightEdge:
        ref.read(viewerProvider.notifier).nextPage();
      case ReaderTapZone.center:
        if (!_isTabletLayoutNow) {
          _chromeVisible.value = !_chromeVisible.value;
          return;
        }
        if (!ref.read(readerChromeAutohideProvider)) return;
        if (_isAutoHideForced()) return;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) return;
        if (_appPaused) return;
        _tabletChromeVisible.value = !_tabletChromeVisible.value;
        _autoHideIdle = Duration.zero;
    }
  }

  bool get _isTabletLayoutNow =>
      PlatformHost.current.touch &&
      !isCompactWidth(MediaQuery.sizeOf(context).width);

  bool get _readerContentReady {
    if (_opening) return false;
    final viewer = ref.read(viewerProvider);
    return !viewer.loading && viewer.error == null;
  }

  bool _isAutoHideForced() {
    final viewer = ref.read(viewerProvider);
    return viewer.openSidebar != null ||
        ref.read(aiProvider).aiPanelOpen ||
        ref.read(markToolProvider).tool != null;
  }

  bool _isAutoHidePaused() {
    if (!_readerContentReady) return true;
    if (_activePointers > 0) return true;
    if (_scrollActive) return true;
    if (_appPaused) return true;
    if (_isAutoHideForced()) return true;
    final selection = ref.read(selectionProvider);
    if (selection.selection != null ||
        selection.toolbarAnchor != null ||
        selection.composerPos != null ||
        selection.noteTargetId != null) {
      return true;
    }
    final route = ModalRoute.of(context);
    return route != null && !route.isCurrent;
  }

  void _onTabletPointerDown() {
    _activePointers++;
    _autoHideIdle = Duration.zero;
  }

  void _onTabletPointerUp() {
    if (_activePointers > 0) _activePointers--;
    _autoHideIdle = Duration.zero;
  }

  void _showTabletChrome() {
    if (!_isTabletLayoutNow) return;
    _autoHideIdle = Duration.zero;
    if (!_tabletChromeVisible.value) _tabletChromeVisible.value = true;
  }

  void _hideTabletChrome() {
    if (!_isTabletLayoutNow) return;
    if (!ref.read(readerChromeAutohideProvider)) return;
    if (_isAutoHideForced()) return;
    _autoHideIdle = Duration.zero;
    _tabletChromeVisible.value = false;
  }

  void _scheduleAutoHideSync() {
    if (_autoHideSyncScheduled) return;
    _autoHideSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoHideSyncScheduled = false;
      if (!mounted) return;
      _syncAutoHideTicker();
    });
  }

  void _startAutoHideTicker() {
    if (_autoHideTicker != null) return;
    _autoHideTicker = Timer.periodic(_autoHideTick, (_) => _onAutoHideTick());
  }

  void _stopAutoHideTicker() {
    _autoHideTicker?.cancel();
    _autoHideTicker = null;
    _autoHideIdle = Duration.zero;
  }

  void _syncAutoHideTicker() {
    if (!mounted) return;
    final tablet = _isTabletLayoutNow;
    final autoHide = ref.read(readerChromeAutohideProvider);
    if (tablet != _lastTabletLayout) {
      _lastTabletLayout = tablet;
      _autoHideIdle = Duration.zero;
      if (tablet) {
        _tabletChromeVisible.value = true;
      } else {
        _chromeVisible.value = true;
      }
    }
    if (tablet) {
      final viewer = ref.read(viewerProvider);
      if (viewer.openSidebar != null && ref.read(aiProvider).aiPanelOpen) {
        ref.read(viewerProvider.notifier).toggleSidebar(viewer.openSidebar!);
      }
    }
    if (!tablet || !autoHide) {
      _stopAutoHideTicker();
      if (tablet && !_tabletChromeVisible.value) {
        _tabletChromeVisible.value = true;
      }
      return;
    }
    _startAutoHideTicker();
  }

  void _onAutoHideTick() {
    if (!mounted || !_isTabletLayoutNow) return;
    if (!ref.read(readerChromeAutohideProvider)) {
      if (!_tabletChromeVisible.value) _tabletChromeVisible.value = true;
      return;
    }
    if (!_readerContentReady) {
      _autoHideIdle = Duration.zero;
      return;
    }
    if (_isAutoHideForced()) {
      if (!_tabletChromeVisible.value) _tabletChromeVisible.value = true;
      _autoHideIdle = Duration.zero;
      return;
    }
    if (!_tabletChromeVisible.value) return;
    if (_isAutoHidePaused()) {
      _autoHideIdle = Duration.zero;
      return;
    }
    _autoHideIdle += _autoHideTick;
    if (_autoHideIdle >= _autoHideDelay) {
      _autoHideIdle = Duration.zero;
      _tabletChromeVisible.value = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final paused = state != AppLifecycleState.resumed;
    if (paused == _appPaused) return;
    _appPaused = paused;
    _autoHideIdle = Duration.zero;
  }

  @override
  void didChangeMetrics() {
    // Rotation / window resize restarts the idle countdown but keeps the
    // current chrome visibility.
    _autoHideIdle = Duration.zero;
  }

  void _setVisible(OverlayPortalController c, bool show) {
    if (show && !c.isShowing) c.show();
    if (!show && c.isShowing) c.hide();
  }

  /// Clamps the AI panel so the reading area keeps at least
  /// [PanelLayout.minContentWidth] logical pixels (plan §1 v4.2); if even its
  /// minimum does not fit, the left sidebar is collapsed with a one-time hint.
  /// The 对照 view needs no clamping: it is a 50/50 split INSIDE the content
  /// area, so the original always keeps half of whatever is available.
  ///
  /// Runs in a post-frame callback: the widths live in [PanelLayoutNotifier],
  /// and mutating a provider during build is not allowed.
  void _enforceContentMinimum(
    double available, {
    required bool aiOpen,
    required bool sidebarOpen,
    required double sidebarWidth,
    required BuildContext context,
  }) {
    if (available <= 0) return;
    final layout = ref.read(panelLayoutProvider);
    final aiW = aiOpen ? layout.aiPanelWidth : 0.0;
    // Each docked panel adds a 2 × 8px gutter outside its resize width, so
    // the reading area's reserve must include it (spec §3.5).
    final gutter =
        (sidebarOpen ? readerDockGutter * 2 : 0.0) +
        (aiOpen ? readerDockGutter * 2 : 0.0);
    final content = available - sidebarWidth - aiW - gutter;
    if (content >= PanelLayout.minContentWidth) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(panelLayoutProvider.notifier);
      var deficit = PanelLayout.minContentWidth - content;

      // The AI panel is the only right-side panel: it gives way to the
      // reading minimum first (the sidebar collapses below if still tight).
      if (aiOpen && deficit > 0) {
        final cur = ref.read(panelLayoutProvider);
        final next = (cur.aiPanelWidth - deficit).clamp(
          PanelLayout.minAiPanelWidth,
          cur.aiPanelWidth,
        );
        deficit -= cur.aiPanelWidth - next;
        notifier.clampAiPanel(next);
      }
      if (deficit != PanelLayout.minContentWidth - content) notifier.commit();

      // Still not enough room -> collapse the left sidebar (once).
      if (deficit > 0 && sidebarOpen) {
        if (!_sidebarCollapseNotified) {
          _sidebarCollapseNotified = true;
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(const SnackBar(content: Text('阅读区空间不足，已自动收起左侧栏')));
        }
        final side = ref.read(viewerProvider).openSidebar;
        if (side != null) {
          ref.read(viewerProvider.notifier).toggleSidebar(side);
        }
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Leave reading mode (restore system bars / allow the screen to sleep).
    PlatformHost.current.readerExited();
    // Release the reader's resident memory (references captured in initState
    // because `ref` is already disposed here). Child widgets are unmounted
    // first, so the translated cache may dispose its owned images; the
    // bitmap / thumbnail caches drop references and let the engine reclaim
    // the pixels. Without this, up to ~200MB of decoded pages plus the Rust
    // document handle and OCR engines outlived the reading session.
    _bitmapCache.trim();
    _thumbnailCache.clear();
    _translatedCache.clearAll();
    // Best-effort native release: widget-test harnesses run without FRB
    // initialized, where these throw synchronously -- dispose must not throw.
    try {
      final path = _openStoredPath;
      if (path != null) {
        unawaited(_viewerNotifier.closeDocument(path));
      }
      unawaited(_readerRepo.releaseOcrEngine());
    } catch (_) {}
    _stopAutoHideTicker();
    _chromeVisible.dispose();
    _tabletChromeVisible.dispose();
    _selectionSub.close();
    _viewerSub.close();
    _aiSub.close();
    _tapSub.close();
    _bookPathSub.close();
    _aiPanelSub.close();
    _sidebarSub.close();
    super.dispose();
  }

  /// Global shortcuts (FEATURES 8.6 / 8.x): Esc clears the selection and
  /// closes floating editors; Ctrl+S exports annotations (last format);
  /// Ctrl+Z / Ctrl+Shift+Z undo / redo image-layer mark edits (5.7). The AI
  /// result card is NOT closed here -- it stays open until the user clicks
  /// its close button.
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    // Volume keys page the book on touch platforms (a one-hand reading
    // habit). The host decides; desktop always declines.
    final editing = FocusManager.instance.primaryFocus?.context?.widget
            is EditableText ||
        ref.read(selectionProvider).composerPos != null;
    if (PlatformHost.current.handleReaderKey(
      event,
      editing: editing,
      nextPage: () => ref.read(viewerProvider.notifier).nextPage(),
      previousPage: () => ref.read(viewerProvider.notifier).prevPage(),
    )) {
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      ref.read(selectionProvider.notifier).clear();
      // Esc also dismisses the full-text search hit highlight (M6, 3.5.3).
      ref.read(searchHitProvider.notifier).state = null;
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isControlPressed) {
      if (event.logicalKey == LogicalKeyboardKey.keyS) {
        exportAnnotations(context, ref);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyZ) {
        final notifier = ref.read(imageMarkProvider.notifier);
        if (HardwareKeyboard.instance.isShiftPressed) {
          notifier.redo();
        } else {
          notifier.undo();
        }
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(viewerProvider);
    final autoHide = ref.watch(readerChromeAutohideProvider);
    _scheduleAutoHideSync();
    final theme = Theme.of(context);
    final glass = theme.extension<SkinSpec>()?.glass;
    final palette = theme.extension<ReadingPalette>();
    final readerBackground = glass != null ? palette?.canvas : null;
    if (_opening) {
      return Scaffold(backgroundColor: readerBackground, body: const LoadingState());
    }
    final aiOpen = ref.watch(aiProvider.select((s) => s.aiPanelOpen));
    final translateOpen = ref.watch(
      translationPaneProvider.select((s) => s.open),
    );
    // Selection is transient UI too. Watching whether one exists (rather than
    // reading it only inside the pop callback) rebuilds the PopScope when a
    // selection appears, so back clears the selection instead of popping the
    // reader.
    final hasSelection = ref.watch(
      selectionProvider.select((s) => s.selection != null),
    );
    // Book snapshot for the AI widgets (per-book conversation windows,
    // 6.5.4); the AI notifier itself never reads the viewer state.
    final book = state.book;

    if (_compactPhone(context) && !state.loading && state.error == null) {
      _downgradeModeForPhone();
    }

    if (state.loading) {
      return Scaffold(backgroundColor: readerBackground, body: const LoadingState());
    }

    if (state.error != null) {
      return Scaffold(
        backgroundColor: readerBackground,
        body: EmptyState(
          icon: LucideIcons.circleAlert,
          iconSize: 48,
          message: state.error!,
          action: FilledButton(
            onPressed: () => navigateBack(GoRouter.of(context)),
            child: const Text('返回书库'),
          ),
        ),
      );
    }

    final tablet = _isTabletLayoutNow;
    final ({Widget? top, Widget? bottom}) bars = tablet
        ? (top: null, bottom: null)
        : PlatformHost.current.readerBars(
            context,
            ref,
            visibility: _chromeVisible,
          );

    return PopScope(
      // Android back button: close transient UI before leaving the reader.
      // Returning false keeps the route (the reader is the last stop before
      // the library, so the fall-through goes back there).
      canPop: !_hasTransientUi(
        state,
        aiOpen,
        translateOpen,
        hasSelection: hasSelection,
      ),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _dismissTransientUi(state, aiOpen, translateOpen);
      },
      child: Scaffold(
        backgroundColor: readerBackground,
        body: Focus(
          autofocus: true,
          onKeyEvent: _onKeyEvent,
          child: Stack(
            children: [
              Column(
                children: [
                  // The platform decides the chrome: one dense toolbar on
                  // desktop, two bars on phones. Both read the same viewer
                  // state, so the widgets below stay platform-neutral.
                  if (bars.top != null) bars.top!,
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if (tablet) {
                          return _buildTabletLayout(
                            context,
                            state,
                            aiOpen: aiOpen,
                            translateOpen: translateOpen,
                            autoHide: autoHide,
                          );
                        }
                        // Phones: panels are full-surface overlays, so the
                        // reading area never gets squeezed to a sliver.
                        if (isCompactWidth(
                          constraints.maxWidth,
                        )) {
                          return Stack(
                            children: [
                              _buildContent(context, state),
                              if (state.openSidebar != null)
                                Positioned.fill(
                                  child: Material(
                                    color: glass != null
                                        ? Colors.transparent
                                        : Theme.of(context).colorScheme.surface,
                                    child: SafeArea(
                                      child: OverlayPanel(
                                        title: _sidebarTitle(state.openSidebar!),
                                        onClose: () => ref
                                            .read(viewerProvider.notifier)
                                            .toggleSidebar(state.openSidebar!),
                                        child: _buildSidebar(state),
                                      ),
                                    ),
                                  ),
                                ),
                              if (aiOpen)
                                Positioned.fill(
                                  child: Material(
                                    color: glass?.shellFallbackFill ??
                                        Theme.of(context).colorScheme.surface,
                                    child: SafeArea(
                                      child: AiPanelSide(
                                        bookId: book?.id,
                                        bookTitle: book?.title,
                                        fullScreen: true,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        }
                        // Tablet / desktop: fixed side panels with drag
                        // handles, as before.
                        // Keep the reading area usable when several panels are
                        // open (plan §1 v4.2): clamp the earlier-opened panel
                        // first, then any remaining panel.
                        _enforceContentMinimum(
                          constraints.maxWidth,
                          aiOpen: aiOpen,
                          sidebarOpen: state.openSidebar != null,
                          sidebarWidth: state.openSidebar == null
                              ? 0
                              : ref
                                    .read(panelLayoutProvider)
                                    .widthFor(state.openSidebar!),
                          context: context,
                        );
                        return Row(
                          children: [
                            if (state.openSidebar != null) ...[
                              ReaderDockPanel(child: _buildSidebar(state)),
                              // Drag the sidebar's right edge to resize it
                              // (FEATURES 3.4.4); the content Expanded reflows.
                              PanelResizeHandle(
                                onResize: (dx) => ref
                                    .read(panelLayoutProvider.notifier)
                                    .resizeSidebar(state.openSidebar!, dx),
                                onResizeEnd: () => ref
                                    .read(panelLayoutProvider.notifier)
                                    .commit(),
                              ),
                            ],
                            Expanded(
                              child: translateOpen
                                  ? _buildSplitContent(context, state)
                                  : _buildContent(context, state),
                            ),
                            if (aiOpen) ...[
                              // The AI panel stays a resizable side panel;
                              // its handle is right-aligned, so a drag left
                              // (negative dx) widens it.
                              PanelResizeHandle(
                                onResize: (dx) => ref
                                    .read(panelLayoutProvider.notifier)
                                    .resizeAiPanel(-dx),
                                onResizeEnd: () => ref
                                    .read(panelLayoutProvider.notifier)
                                    .commit(),
                              ),
                              ReaderDockPanel(
                                child: AiPanelSide(
                                  bookId: book?.id,
                                  bookTitle: book?.title,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                  if (bars.bottom != null) bars.bottom!,
                ],
              ),
              // Floating selection UI (rendered above everything, in the
              // app-level Overlay so they are never clipped). The scan prompt
              // (FEATURES 7.1.2) lives inside each page instead: it anchors to
              // the page's top-left corner and scrolls with it.
              // The annotation tools are NOT here: they render inline in the
              // reader toolbar's middle section (MarkToolOptions).
              OverlayPortal(
                controller: _toolbarController,
                overlayChildBuilder: (_) =>
                    FloatingToolbar(bookId: book?.id, bookTitle: book?.title),
              ),
              OverlayPortal(
                controller: _composerController,
                overlayChildBuilder: (_) => const NoteComposer(),
              ),
              OverlayPortal(
                controller: _noteController,
                overlayChildBuilder: (_) => const NotePopup(),
              ),
              OverlayPortal(
                controller: _aiCardController,
                overlayChildBuilder: (_) =>
                    ResultCard(bookId: book?.id, bookTitle: book?.title),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tablet reader layout: either the auto-hidden floating top chrome over a
  /// full-height reading surface, or the docked desktop-style chrome above it.
  ///
  /// The phone and desktop branches never call this; they keep their existing
  /// bars / docked panels.
  Widget _buildTabletLayout(
    BuildContext context,
    ViewerState state, {
    required bool aiOpen,
    required bool translateOpen,
    required bool autoHide,
  }) {
    final markActive = ref.watch(
      markToolProvider.select((s) => s.tool != null),
    );
    final panelOpen = state.openSidebar != null || aiOpen;
    final forcedVisible = panelOpen || markActive;
    final content = translateOpen
        ? _buildSplitContent(context, state)
        : _buildContent(context, state);
    final chrome = TabletReaderChrome(
      onBack: () => navigateBack(GoRouter.of(context)),
      onHide: _hideTabletChrome,
      showHide: autoHide && !forcedVisible,
    );

    final Widget layout;
    if (autoHide) {
      final topInset = tabletReaderTopInset(context) + 44 + 48;
      layout = Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: content),
          Positioned.fill(
            top: topInset,
            child: _buildTabletPanelLayer(
              context,
              state,
              aiOpen: aiOpen,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: _tabletChromeVisible,
              child: chrome,
              builder: (context, visible, child) {
                final reduceMotion = MediaQuery.of(context).disableAnimations;
                final duration = reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180);
                return IgnorePointer(
                  key: const Key('tablet-reader-chrome-overlay'),
                  ignoring: !visible,
                  child: ExcludeSemantics(
                    excluding: !visible,
                    child: ExcludeFocus(
                      excluding: !visible,
                      child: AnimatedSlide(
                        offset: visible ? Offset.zero : const Offset(0, -1),
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        child: AnimatedOpacity(
                          opacity: visible ? 1 : 0,
                          duration: duration,
                          curve: Curves.easeOut,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
    } else {
      layout = Column(
        children: [
          chrome,
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(child: content),
                Positioned.fill(
                  child: _buildTabletPanelLayer(
                    context,
                    state,
                    aiOpen: aiOpen,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return SizedBox.expand(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _onTabletPointerDown(),
        onPointerUp: (_) => _onTabletPointerUp(),
        onPointerCancel: (_) => _onTabletPointerUp(),
        child: layout,
      ),
    );
  }

  /// Modal scrim + one floating panel (left sidebar or right AI) for the
  /// tablet reader. The top chrome is outside this layer and stays interactive.
  Widget _buildTabletPanelLayer(
    BuildContext context,
    ViewerState state, {
    required bool aiOpen,
  }) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final panelLayout = ref.watch(panelLayoutProvider);
    final sidebarType = state.openSidebar;
    final leftSidebar = aiOpen ? null : sidebarType;
    final panelOpen = leftSidebar != null || aiOpen;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);

    void closePanel() {
      if (aiOpen) {
        ref.read(aiProvider.notifier).togglePanel();
      } else if (leftSidebar != null) {
        ref.read(viewerProvider.notifier).toggleSidebar(leftSidebar);
      }
    }

    final Widget? panel;
    if (leftSidebar != null) {
      panel = _TabletPanelTransition(
        key: ValueKey('tablet-left-${leftSidebar.name}'),
        side: _TabletPanelSide.left,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 12,
              top: 12,
              bottom: 12 + bottomInset,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: panelLayout.widthFor(leftSidebar),
                    child: OverlayPanel(
                      floating: true,
                      title: _sidebarTitle(leftSidebar),
                      onClose: closePanel,
                      child: _buildSidebar(state),
                    ),
                  ),
                  PanelResizeHandle(
                    onResize: (dx) => ref
                        .read(panelLayoutProvider.notifier)
                        .resizeSidebar(leftSidebar, dx),
                    onResizeEnd: () =>
                        ref.read(panelLayoutProvider.notifier).commit(),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else if (aiOpen) {
      panel = _TabletPanelTransition(
        key: const ValueKey('tablet-ai'),
        side: _TabletPanelSide.right,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              right: 12,
              top: 12,
              bottom: 12 + bottomInset,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PanelResizeHandle(
                    onResize: (dx) => ref
                        .read(panelLayoutProvider.notifier)
                        .resizeAiPanel(-dx),
                    onResizeEnd: () =>
                        ref.read(panelLayoutProvider.notifier).commit(),
                  ),
                  SizedBox(
                    width: panelLayout.aiPanelWidth,
                    child: AppGlassSurface(
                      layer: AppGlassLayer.shell,
                      radius: spec?.panelRadius,
                      blur: true,
                      child: AiPanelSide(
                        bookId: state.book?.id,
                        bookTitle: state.book?.title,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      panel = null;
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !panelOpen,
            child: ExcludeSemantics(
              excluding: !panelOpen,
              child: AnimatedOpacity(
                opacity: panelOpen ? 1 : 0,
                duration: duration,
                curve: Curves.easeOut,
                child: ModalBarrier(
                  dismissible: panelOpen,
                  onDismiss: panelOpen ? closePanel : null,
                  color: theme.colorScheme.scrim.withValues(alpha: 0.32),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: duration,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final side = child is _TabletPanelTransition
                  ? child.side
                  : _TabletPanelSide.left;
              final begin = side == _TabletPanelSide.left
                  ? const Offset(-0.08, 0)
                  : const Offset(0.08, 0);
              return IgnorePointer(
                ignoring: animation.status == AnimationStatus.reverse,
                child: FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: begin,
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
              );
            },
            child:
                panel ??
                const SizedBox.shrink(key: ValueKey('tablet-panel-none')),
          ),
        ),
      ],
    );
  }

  /// Whether the back button should first dismiss something inside the reader.
  bool _hasTransientUi(
    ViewerState state,
    bool aiOpen,
    bool translateOpen, {
    required bool hasSelection,
  }) {
    return hasSelection ||
        state.openSidebar != null ||
        aiOpen ||
        translateOpen;
  }

  void _dismissTransientUi(
    ViewerState state,
    bool aiOpen,
    bool translateOpen,
  ) {
    if (ref.read(selectionProvider).selection != null) {
      ref.read(selectionProvider.notifier).clear();
      return;
    }
    if (aiOpen) {
      ref.read(aiProvider.notifier).togglePanel();
      return;
    }
    if (state.openSidebar != null) {
      ref.read(viewerProvider.notifier).toggleSidebar(state.openSidebar!);
      return;
    }
    if (translateOpen) {
      ref.read(translationPaneProvider.notifier).toggle();
    }
  }

  String _sidebarTitle(SidebarType type) => switch (type) {
        SidebarType.thumbnails => '缩略图',
        SidebarType.outline => '目录',
        SidebarType.annotations => '标注',
      };

  Widget _buildSidebar(ViewerState state) {
    switch (state.openSidebar!) {
      case SidebarType.thumbnails:
        return ThumbnailRail(
          onJump: (page) => _jumpToPage(page + 1), // 0-indexed -> 1-indexed
        );
      case SidebarType.outline:
        return OutlineTree(onJump: (page) => _jumpToPage(page + 1));
      case SidebarType.annotations:
        return NotesRail(onJump: (page) => _jumpToPage(page + 1));
    }
  }

  /// 对照 view (plan §1 v4.2): the reading area splits 50/50 -- the original
  /// page on the left, its translation on the right, no drag handle (like the
  /// double-page mode). The translation column follows the original's current
  /// page; the original keeps every interaction (zoom, selection, marks).
  ///
  /// Which pane appears is platform-decided: desktop keeps the RetainPDF
  /// layout-preserving PDF; Android uses the text-level column (no Python).
  Widget _buildSplitContent(BuildContext context, ViewerState state) {
    final bookId = state.book?.id;
    final mobile = _compactPhone(context);
    final Widget translated = bookId == null
        ? const SizedBox.shrink()
        : PlatformHost.current.translatedPane(bookId);

    // Phone: half a phone width of translated text is unreadable. Show one
    // pane at a time with a segmented switch; the reader toolbar's 对照 button
    // still turns the whole mode off.
    if (mobile) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('原文')),
                ButtonSegment(value: true, label: Text('译文')),
              ],
              selected: {_mobileShowTranslation},
              onSelectionChanged: (selected) => setState(
                () => _mobileShowTranslation = selected.first,
              ),
              showSelectedIcon: false,
            ),
          ),
          Expanded(
            child: _mobileShowTranslation
                ? translated
                : _buildContent(context, state),
          ),
        ],
      );
    }

    // Double-page spread: both halves share the reading background, the
    // pages are separated by the same gutter the double views use.
    return Row(
      children: [
        Expanded(child: _buildContent(context, state)),
        const SizedBox(width: 12),
        Expanded(child: translated),
      ],
    );
  }

  Widget _buildContent(BuildContext context, ViewerState state) {
    // Any scroll (page flips included) invalidates the selection: its
    // floating toolbar anchor no longer matches the content on screen.
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification) {
          _scrollActive = true;
        } else if (notification is ScrollEndNotification) {
          _scrollActive = false;
        }
        // Any page scroll or page flip counts as reader activity.
        _autoHideIdle = Duration.zero;
        final sel = ref.read(selectionProvider);
        if (sel.selection != null || sel.toolbarAnchor != null) {
          ref.read(selectionProvider.notifier).clear();
        }
        return false;
      },
      child: Listener(
        // Ctrl+scroll zoom (FEATURES 3.2.2 / 8.7).
        onPointerSignal: (signal) {
          if (signal is PointerScrollEvent &&
              HardwareKeyboard.instance.isControlPressed) {
            final delta = signal.scrollDelta.dy > 0 ? -0.1 : 0.1;
            ref.read(viewerProvider.notifier).setZoom(state.zoom + delta);
          }
        },
        // Touch platforms add pinch-to-zoom and double-tap; desktop gets the
        // bare scroll surface (wheel + Ctrl+wheel are handled inside it).
        child: PlatformHost.current.wrapReadingSurface(
          child: const PdfPageScroll(),
          gestures: ReadingGestures(
            onZoomStart: (pointerCount) => _onZoomStart(pointerCount),
            onZoomUpdate: (scale, pointerCount) =>
                _onZoomUpdate(scale, pointerCount),
            onDoubleTap: _onDoubleTap,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Touch zoom
  // ---------------------------------------------------------------------

  /// Zoom at the start of a pinch (null while the gesture has one pointer,
  /// which is a scroll, not a zoom).
  double? _pinchStartZoom;

  void _onZoomStart(int pointerCount) {
    _pinchStartZoom =
        pointerCount > 1 ? ref.read(viewerProvider).zoom : null;
  }

  void _onZoomUpdate(double scale, int pointerCount) {
    final start = _pinchStartZoom;
    if (start == null || pointerCount < 2) return;
    // [scale] is relative to the gesture start; accumulate from the recorded
    // zoom so slow pinches do not drift.
    ref.read(viewerProvider.notifier).setZoom(start * scale);
  }

  void _onDoubleTap() {
    final viewer = ref.read(viewerProvider);
    ref
        .read(viewerProvider.notifier)
        .setZoom(doubleTapReaderZoom(viewer.zoom));
  }


  void _jumpToPage(int page) {
    ref.read(viewerProvider.notifier).setPage(page);
    // The PdfPageScroll reads currentPage from state and scrolls.
  }
}
