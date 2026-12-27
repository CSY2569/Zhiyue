import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:window_manager/window_manager.dart';

import 'package:rbwa/core/navigation.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/features/shell/tablet_title_bar_row.dart';
import 'package:rbwa/router/app_router.dart';
import 'package:rbwa/platform/platform_host.dart';

/// Custom frameless title bar (FEATURES 8.1).
///
/// Replaces the system title bar. Provides:
///   - drag region (move window) via [DragToMoveArea]
///   - centered current title (caller-supplied)
///   - window controls: minimize / maximize-restore / close
///   - a "back to library" affordance when in the reader
///
/// Wired to [WindowManager] which must be initialized in main.dart.
///
/// Note: this widget is rendered inside `MaterialApp.router`'s `builder`,
/// which is *above* the GoRouter sub-tree. Therefore it must not use
/// `context.go()` (no GoRouterState is available); it uses the [appRouter]
/// singleton directly.
class AppTitleBar extends StatelessWidget {
  const AppTitleBar({
    super.key,
    this.title = '智阅',
    this.showBack = false,
    this.onMenu,
    this.menuTooltip = '打开书库分类',
    this.trailing,
  });

  /// Centered title text (book name in reader mode, app name otherwise).
  final String title;

  /// Whether to show the "back to library" button (reader mode).
  final bool showBack;

  /// Opens the library's category drawer on compact widths.
  final VoidCallback? onMenu;

  /// Tooltip for the [onMenu] entry.
  final String menuTooltip;

  /// Optional action on the right of the touch-tablet title bar.
  ///
  /// The desktop window controls and the phone title bar do not use this slot.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final scheme = theme.colorScheme;
    final surface = scheme.surfaceContainerLow;
    final ruleColor = spec?.hairline ?? scheme.outlineVariant;
    final glass = spec?.glass;
    // Android draws its own system status bar; a 40px fake title bar with
    // minimize/maximize/close would be wrong there. Keep only a back
    // affordance when the route has a parent, and the library menu when the
    // compact drawer has an entry point.
    if (PlatformHost.current.touch) {
      final tablet = PlatformHost.current.tabletLayout(
        MediaQuery.sizeOf(context).width,
      );
      if (!showBack && onMenu == null && trailing == null) {
        return const SizedBox.shrink();
      }
      final decoration = BoxDecoration(
        color: glass?.shellFill ?? surface,
        border: Border(
          bottom: BorderSide(color: glass?.shellBorder ?? ruleColor),
        ),
      );
      final row = TabletTitleBarRow(
        title: title,
        leading: showBack
            ? IconButton(
                icon: const Icon(LucideIcons.arrowLeft, size: 20),
                tooltip: '返回书库',
                onPressed: () => navigateBack(appRouter),
              )
            : onMenu != null
                ? IconButton(
                    icon: const Icon(LucideIcons.menu, size: 20),
                    tooltip: menuTooltip,
                    onPressed: onMenu,
                  )
                : null,
        trailing: trailing,
      );
      if (tablet) {
        // Let the tablet title-bar surface extend behind the visible system
        // status bar; the 44dp content row stays below the safe area. The
        // phone keeps its existing SafeArea-inset bar.
        return Container(
          decoration: decoration,
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: row,
        );
      }
      return SafeArea(
        bottom: false,
        child: Container(
          height: 44,
          decoration: decoration,
          child: row,
        ),
      );
    }
    return Container(
      key: const Key('title-bar'),
      height: 40,
      decoration: BoxDecoration(
        color: glass?.shellFill ?? surface,
        border: Border(
          bottom: BorderSide(color: glass?.shellBorder ?? ruleColor),
        ),
      ),
      child: Row(
        children: [
          if (showBack)
            IconButton(
              icon: const Icon(LucideIcons.arrowLeft, size: 20),
              tooltip: '返回书库',
              onPressed: () => navigateBack(appRouter),
            )
          else if (onMenu != null)
            IconButton(
              icon: const Icon(LucideIcons.menu, size: 20),
              tooltip: menuTooltip,
              onPressed: onMenu,
            )
          else
            const SizedBox(width: 8),
          // Drag region fills the space between controls.
          Expanded(
            child: DragToMoveArea(
              child: Center(
                child: Text(
                  title,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          _WindowControls(),
        ],
      ),
    );
  }
}

class _WindowControls extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconColor = theme.colorScheme.onSurface;
    return Row(
      children: [
        IconButton(
          icon: Icon(LucideIcons.minus, size: 20, color: iconColor),
          tooltip: '最小化',
          onPressed: () => windowManager.minimize(),
        ),
        IconButton(
          icon: Icon(LucideIcons.square, size: 16, color: iconColor),
          tooltip: '最大化/还原',
          onPressed: () async {
            if (await windowManager.isMaximized()) {
              await windowManager.unmaximize();
            } else {
              await windowManager.maximize();
            }
          },
        ),
        IconButton(
          icon: Icon(LucideIcons.x, size: 20, color: iconColor),
          tooltip: '关闭',
          onPressed: () => windowManager.close(),
        ),
      ],
    );
  }
}
