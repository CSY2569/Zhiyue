import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/features/bilingual/widgets/translated_pane.dart';
import 'package:rbwa/features/reader/widgets/reader_toolbar.dart';
import 'package:rbwa/platform/desktop/desktop_host.dart';
import 'package:rbwa/platform/display_metrics.dart';

/// Result of a platform bootstrap step (currently: OCR model installation).
class BootStatus {
  const BootStatus({required this.installed, this.error});

  const BootStatus.ready() : installed = true, error = null;

  final bool installed;
  final String? error;
}

/// Reading-surface gestures a platform may wrap the page scroll with.
///
/// Desktop passes nothing (mouse wheel + Ctrl+wheel zoom are handled inside
/// the scroll widget); touch platforms hook pinch-to-zoom and double-tap.
class ReadingGestures {
  const ReadingGestures({
    required this.onZoomStart,
    required this.onZoomUpdate,
    required this.onDoubleTap,
  });

  /// Called with the gesture's pointer count at scale-start.
  final void Function(int pointerCount) onZoomStart;

  /// Called with the cumulative scale and the current pointer count.
  final void Function(double scale, int pointerCount) onZoomUpdate;

  final VoidCallback onDoubleTap;
}

/// The single seam between shared UI and platform-specific behaviour.
///
/// Shared widgets never test `Platform.isAndroid` or `Platform.isIOS`
/// directly. They ask [PlatformHost.current] instead, so the desktop and
/// Android branches can each supply their own implementation while every
/// widget stays byte-identical across the two branches.
///
/// Layout decisions that only depend on the available width (a narrow window
/// on desktop behaves like a phone) are NOT platform differences and stay in
/// the shared widgets as `isCompactWidth`.
abstract class PlatformHost {
  const PlatformHost();

  static PlatformHost _current = const DesktopPlatformHost();

  /// The installed host. [DesktopPlatformHost] by default, so widget tests and
  /// the desktop branch behave identically without extra setup.
  static PlatformHost get current => _current;

  static void install(PlatformHost host) => _current = host;

  /// Touch-first input: haptics, long-press selection, long-press drag.
  bool get touch => false;

  /// Phone-shaped layout: a touch device on a narrow screen.
  ///
  /// Used where the phone layout differs structurally from the tablet/desktop
  /// one: drawer instead of a nav rail, two reader bars instead of one
  /// toolbar, one bilingual pane at a time. A tablet at 776dp is touch but
  /// wide, so it keeps the side-column layout.
  bool phoneLayout(double width) => touch && isCompactWidth(width);

  /// Tablet desktop layout: a touch device whose window is wide enough for
  /// the desktop-style single toolbar, title bar and floating panels. A wide
  /// phone in landscape follows the same width-based rule as every other
  /// layout decision; phones below 700dp stay on the compact layout.
  bool tabletLayout(double width) => touch && !isCompactWidth(width);

  /// Compact form for self-contained controls (floating toolbar, note
  /// composer, result card, conversation list).
  ///
  /// These widgets stack vertically whenever either condition holds: any
  /// touch device (a landscape tablet still must not overflow) or any narrow
  /// window. This matches the pre-split behaviour of those widgets, which
  /// used `isMobile || isCompactWidth`.
  bool compactUi(double width) => touch || isCompactWidth(width);

  /// Whether a first-run model install screen is required.
  bool get needsModelInstall => false;

  /// Configure the OS window before the first frame.
  Future<void> prepareWindow() async {}

  /// Initialize the Rust core. Returns false when it is unusable.
  Future<bool> initCore() async => true;

  /// The geometry of the display the window is currently on, or null when the
  /// platform cannot report it.
  Future<MonitorMetrics?> currentMonitorMetrics() async => null;

  /// Call [onChanged] (debounced by the platform) when the window or display
  /// geometry may have changed. Implementations must not poll while idle.
  void listenForDisplayChanges(VoidCallback onChanged) {}

  /// Register process-level callbacks (memory pressure, etc.).
  void attachLifecycle(ProviderContainer container) {}

  /// Make bundled models available. Called only when [needsModelInstall].
  Future<BootStatus> ensureModels({
    void Function(double progress, String file)? onProgress,
  }) async =>
      const BootStatus.ready();

  /// Wrap the whole app (refresh-rate policy, for example).
  Widget wrapApp(Widget child) => child;

  /// Files handed to the app by the OS (Android ACTION_VIEW / ACTION_SEND).
  Future<List<String>> takeIncomingFiles() async => const [];

  /// The 对照 view's right pane for [bookId].
  Widget translatedPane(int bookId) => const TranslatedColumn();

  /// Reader chrome. Either bar may be null.
  ({Widget? top, Widget? bottom}) readerBars(
    BuildContext context,
    WidgetRef ref, {
    required ValueListenable<bool> visibility,
  }) =>
      (top: const ReaderToolbar(), bottom: null);

  /// Wrap the page scroll with platform gestures.
  Widget wrapReadingSurface({
    required Widget child,
    required ReadingGestures gestures,
  }) =>
      child;

  /// Enter / leave full-screen reading (immersive mode, keep screen on).
  Future<void> readerEntered() async {}
  Future<void> readerExited() async {}

  /// Handle a reader key event. Returns true when consumed.
  bool handleReaderKey(
    KeyEvent event, {
    required bool editing,
    required VoidCallback nextPage,
    required VoidCallback previousPage,
  }) =>
      false;
}
