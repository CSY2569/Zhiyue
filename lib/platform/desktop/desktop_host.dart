import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'package:rbwa/platform/display_metrics.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/src/rust/api.dart' as rust;

const MethodChannel _displayChannel = MethodChannel('com.zhiyue/display');

/// Formats a screen_retriever display name for the settings UI.
///
/// Windows reports device paths such as `\\.\DISPLAY1`; show the human display
/// number instead. Empty or unknown names fall back to a position-based label
/// so the row still identifies the screen.
String desktopMonitorLabel(String name, int index) {
  final trimmed = name.trim();
  if (trimmed.startsWith(r'\\.\')) {
    final match = RegExp(r'^DISPLAY(\d+)$').firstMatch(trimmed.substring(4));
    if (match != null) return '显示器 ${match.group(1)}';
  }
  if (trimmed.isEmpty || trimmed == 'unknown') return '显示器 ${index + 1}';
  return trimmed;
}

/// Bridges window and display events into one debounced callback for the life
/// of the process. Registered only once; it never polls while idle.
final _DisplayChangeBridge _displayChangeBridge = _DisplayChangeBridge();

/// Desktop (Linux / Windows) host.
///
/// Windows are configured through `window_manager`, the Rust core uses the
/// XDG data dir, and no platform channels are involved. Everything else is
/// the shared fallback behaviour.
class DesktopPlatformHost extends PlatformHost {
  const DesktopPlatformHost();

  @override
  bool get touch => false;

  @override
  bool get needsModelInstall => false;

  @override
  Future<void> prepareWindow() async {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: Size(1280, 800),
        minimumSize: Size(960, 600),
        center: true,
        titleBarStyle: TitleBarStyle.hidden,
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }

  @override
  Future<bool> initCore() async {
    try {
      final rust.InitResult result = await rust.initCore();
      if (!result.ok) {
        debugPrint('core init failed: ${result.error}');
        return false;
      }
      debugPrint(
        'core ready: db=${result.dbPath} schema=${result.schemaVersion}',
      );
      return true;
    } catch (e) {
      debugPrint('core init exception: $e');
      return false;
    }
  }

  @override
  Future<MonitorMetrics?> currentMonitorMetrics() async {
    if (Platform.isLinux) {
      try {
        final Object? result = await _displayChannel.invokeMethod<Object?>(
          'getCurrentMonitorMetrics',
        );
        if (result is! Map) return null;
        return MonitorMetrics.fromPlatformMap(result.cast<Object?, Object?>());
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      } catch (_) {
        return null;
      }
    }
    return _queryScreenRetrieverMetrics();
  }

  Future<MonitorMetrics?> _queryScreenRetrieverMetrics() async {
    try {
      final List<Display> displays = await screenRetriever.getAllDisplays();
      if (displays.isEmpty) return null;
      final Rect windowBounds = await windowManager.getBounds();
      // screen_retriever exposes the work-area origin, not the full monitor
      // origin. Windows constrains normal windows to the work area, so this
      // selects the right display in ordinary layouts; unusual multi-taskbar
      // layouts need a native monitor query when Windows DPI support lands.
      final List<Rect> displayBounds = [
        for (final display in displays)
          Rect.fromLTWH(
            display.visiblePosition?.dx ?? 0,
            display.visiblePosition?.dy ?? 0,
            display.size.width,
            display.size.height,
          ),
      ];
      final int index = currentDisplayIndex(
        windowBounds: windowBounds,
        displayBounds: displayBounds,
      );
      final Display display = displays[index];
      if (!display.size.width.isFinite ||
          !display.size.height.isFinite ||
          display.size.width <= 0 ||
          display.size.height <= 0) {
        return null;
      }
      final String id = display.id.trim();
      final String name = display.name?.trim() ?? '';
      return MonitorMetrics(
        id: id.isEmpty ? 'display-$index' : id,
        label: desktopMonitorLabel(name, index),
        logicalWidth: display.size.width,
        logicalHeight: display.size.height,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void listenForDisplayChanges(VoidCallback onChanged) {
    _displayChangeBridge.start(onChanged);
  }

  @override
  void attachLifecycle(ProviderContainer container) {
    // Desktop has no onTrimMemory hook; the byte-budgeted bitmap cache is the
    // only memory guard needed here.
  }
}

class _DisplayChangeBridge with WindowListener implements ScreenListener {
  static const Duration _debounceDelay = Duration(milliseconds: 250);

  VoidCallback? _onChanged;
  Timer? _debounce;
  bool _registered = false;

  void start(VoidCallback onChanged) {
    _onChanged = onChanged;
    if (_registered) return;
    _registered = true;
    windowManager.addListener(this);
    screenRetriever.addListener(this);
  }

  @override
  void onWindowEvent(String eventName) => _schedule();

  @override
  void onScreenEvent(String eventName) => _schedule();

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, () {
      _debounce = null;
      _onChanged?.call();
    });
  }
}
