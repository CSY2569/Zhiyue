import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/glass_effects_controller.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/theme/reading_theme_controller.dart';
import 'package:rbwa/core/theme/skin_controller.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/reader/providers/bitmap_cache.dart';
import 'package:rbwa/features/reader/providers/thumbnail_cache.dart';
import 'package:rbwa/core/theme/theme_controller.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/router/app_router.dart';

/// Root widget for the RBWA application.
///
/// Resolves the app-wide theme from the [AppSkin] × effective brightness
/// (the theme mode, or the platform brightness under `system`) and attaches
/// the reading palette for the effective reading theme (FEATURES 8.11). The
/// library, settings, title bar and reader all follow it; the
/// [WidgetsBindingObserver] re-resolves when the system switches brightness.
/// The frameless title bar is hosted by the router's
/// [ShellRoute] (see `app_router.dart`), which keeps it above the route
/// outlet so it persists across library / reader / settings routes while
/// still reacting to navigation.
class RbwaApp extends ConsumerStatefulWidget {
  const RbwaApp({super.key});

  @override
  ConsumerState<RbwaApp> createState() => _RbwaAppState();
}

class _RbwaAppState extends ConsumerState<RbwaApp> with WidgetsBindingObserver {
  /// Lets lifecycle callbacks (which run outside any page) show a SnackBar.
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _importIncomingFiles();
  }

  /// Files delivered by ACTION_VIEW / ACTION_SEND (Android): import them once
  /// the library provider is ready. Failures are silent -- the user sees the
  /// normal import path if something is wrong with the file. Desktop hosts
  /// return an empty list, so this is a no-op there.
  Future<void> _importIncomingFiles() async {
    try {
      final paths = await PlatformHost.current.takeIncomingFiles();
      if (paths.isEmpty || !mounted) return;
      final summary =
          await ref.read(libraryBooksProvider.notifier).importFiles(paths);
      if (!mounted) return;
      final parts = <String>[];
      if (summary.imported > 0) parts.add('导入 ${summary.imported} 本');
      if (summary.alreadyExisted > 0) parts.add('已存在 ${summary.alreadyExisted} 本');
      if (summary.failed > 0) parts.add('失败 ${summary.failed} 本');
      if (parts.isNotEmpty) {
        _messengerKey.currentState
            ?.showSnackBar(SnackBar(content: Text(parts.join('，'))));
      }
    } catch (e) {
      debugPrint('incoming import failed: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    // System light/dark flipped: re-resolve the skin brightness (system mode)
    // and the auto reading palette.
    setState(() {});
  }

  @override
  void didHaveMemoryPressure() {
    // System memory pressure: drop the app's largest allocations -- decoded
    // page bitmaps and thumbnails -- and release the resident OCR engines
    // (hundreds of MB for the server model set). The visible page re-renders
    // on demand. Translated-page images stay: their pane may still be
    // painting them, and disposing a ui.Image under a live RawImage throws.
    ref.read(bitmapCacheProvider).trim();
    ref.read(thumbnailCacheProvider.notifier).clear();
    unawaited(ref.read(readerRepositoryProvider).releaseOcrEngine());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A second ACTION_VIEW / ACTION_SEND while the app is already alive arrives
    // through onNewIntent. The native bridge queues it, but Dart only drained
    // that queue in initState before. Drain it again when the activity returns
    // to the foreground (the usual file-manager -> app flow).
    if (state == AppLifecycleState.resumed) {
      unawaited(_importIncomingFiles());
    }
  }

  @override
  Widget build(BuildContext context) {
    final skin = ref.watch(skinControllerProvider);
    final glassEffects = ref.watch(glassEffectsProvider);
    final choice = ref.watch(readingThemeControllerProvider);
    final mode = ref.watch(themeControllerProvider);
    final platform = View.of(context).platformDispatcher.platformBrightness;
    final brightness = mode == ThemeMode.system
        ? platform
        : (mode == ThemeMode.dark ? Brightness.dark : Brightness.light);
    final effective = resolveReadingTheme(choice, mode, platform);
    return MaterialApp.router(
      title: '智阅',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.forSkin(
        skin,
        brightness,
        palette: readingPaletteFor(effective),
        glassEffects: glassEffects,
      ),
      routerConfig: appRouter,
      scaffoldMessengerKey: _messengerKey,
      // Platform wrapper: on Android this installs the refresh-rate policy
      // (panel top rate while active, 30Hz when idle); desktop passes through.
      builder: (context, child) {
        final content =
            skin == AppSkin.glass ? AppBackdrop(child: child!) : child!;
        return PlatformHost.current.wrapApp(content);
      },
    );
  }
}
