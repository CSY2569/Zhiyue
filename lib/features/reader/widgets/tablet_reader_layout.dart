import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/core/widgets/panel_resize_handle.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/ai/widgets/ai_panel_side.dart';
import 'package:rbwa/features/annotation/providers/image_mark_provider.dart';
import 'package:rbwa/features/reader/providers/panel_layout.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/widgets/overlay_panel.dart';
import 'package:rbwa/features/reader/widgets/tablet_reader_chrome.dart';

/// Key of the right-hand AI floating panel; the switcher derives the slide-in
/// edge from it (left panels carry `tablet-left-<name>` keys).
const ValueKey<String> _kAiPanelKey = ValueKey('tablet-ai');
const ValueKey<String> _kNonePanelKey = ValueKey('tablet-panel-none');

/// Tablet reader composition: either the auto-hidden floating top chrome over
/// a full-height reading surface, or the docked desktop-style chrome above it,
/// plus a modal scrim and at most one floating side panel (left sidebar or
/// right AI).
///
/// The reader page owns the auto-hide state machine and the content / sidebar
/// builders; this widget only composes them. Phone and desktop never use it.
class TabletReaderLayout extends ConsumerWidget {
  const TabletReaderLayout({
    super.key,
    required this.state,
    required this.aiOpen,
    required this.translateOpen,
    required this.autoHide,
    required this.chromeVisible,
    required this.onHide,
    required this.onBack,
    required this.onPointerDown,
    required this.onPointerUp,
    required this.buildContent,
    required this.buildSplitContent,
    required this.buildSidebar,
  });

  final ViewerState state;
  final bool aiOpen;
  final bool translateOpen;
  final bool autoHide;
  final ValueListenable<bool> chromeVisible;
  final VoidCallback onHide;
  final VoidCallback onBack;
  final VoidCallback onPointerDown;
  final VoidCallback onPointerUp;
  final Widget Function(BuildContext, ViewerState) buildContent;
  final Widget Function(BuildContext, ViewerState) buildSplitContent;
  final Widget Function(ViewerState) buildSidebar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final markActive = ref.watch(
      markToolProvider.select((s) => s.tool != null),
    );
    final panelOpen = state.openSidebar != null || aiOpen;
    final forcedVisible = panelOpen || markActive;
    final content = translateOpen
        ? buildSplitContent(context, state)
        : buildContent(context, state);
    final chrome = TabletReaderChrome(
      onBack: onBack,
      onHide: onHide,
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
            child: _panelLayer(context, ref, aiOpen: aiOpen),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ValueListenableBuilder<bool>(
              valueListenable: chromeVisible,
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
                Positioned.fill(child: _panelLayer(context, ref, aiOpen: aiOpen)),
              ],
            ),
          ),
        ],
      );
    }

    return SizedBox.expand(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => onPointerDown(),
        onPointerUp: (_) => onPointerUp(),
        onPointerCancel: (_) => onPointerUp(),
        child: layout,
      ),
    );
  }

  /// Modal scrim + one floating panel (left sidebar or right AI). The top
  /// chrome is outside this layer and stays interactive.
  Widget _panelLayer(BuildContext context, WidgetRef ref, {required bool aiOpen}) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final panelLayout = ref.watch(panelLayoutProvider);
    final leftSidebar = aiOpen ? null : state.openSidebar;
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
      panel = KeyedSubtree(
        key: ValueKey('tablet-left-${leftSidebar.name}'),
        child: _panelFrame(
          right: false,
          width: panelLayout.widthFor(leftSidebar),
          bottomInset: bottomInset,
          resizeHandle: PanelResizeHandle(
            onResize: (dx) => ref
                .read(panelLayoutProvider.notifier)
                .resizeSidebar(leftSidebar, dx),
            onResizeEnd: () => ref.read(panelLayoutProvider.notifier).commit(),
          ),
          surface: OverlayPanel(
            floating: true,
            title: leftSidebar.title,
            onClose: closePanel,
            child: buildSidebar(state),
          ),
        ),
      );
    } else if (aiOpen) {
      panel = KeyedSubtree(
        key: _kAiPanelKey,
        child: _panelFrame(
          right: true,
          width: panelLayout.aiPanelWidth,
          bottomInset: bottomInset,
          resizeHandle: PanelResizeHandle(
            onResize: (dx) =>
                ref.read(panelLayoutProvider.notifier).resizeAiPanel(-dx),
            onResizeEnd: () => ref.read(panelLayoutProvider.notifier).commit(),
          ),
          surface: AppGlassSurface(
            layer: AppGlassLayer.shell,
            radius: spec?.panelRadius,
            blur: true,
            child: AiPanelSide(
              bookId: state.book?.id,
              bookTitle: state.book?.title,
            ),
          ),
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
              final right = child.key == _kAiPanelKey;
              final begin = right
                  ? const Offset(0.08, 0)
                  : const Offset(-0.08, 0);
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
            child: panel ?? const SizedBox.shrink(key: _kNonePanelKey),
          ),
        ),
      ],
    );
  }

  /// Shared floating-panel frame: a 12dp-inset edge-anchored row of the panel
  /// surface and its resize handle (handle on the inner edge).
  Widget _panelFrame({
    required bool right,
    required double width,
    required double bottomInset,
    required Widget resizeHandle,
    required Widget surface,
  }) {
    final panelBox = SizedBox(width: width, child: surface);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: right ? null : 12,
          right: right ? 12 : null,
          top: 12,
          bottom: 12 + bottomInset,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: right
                ? [resizeHandle, panelBox]
                : [panelBox, resizeHandle],
          ),
        ),
      ],
    );
  }

}
