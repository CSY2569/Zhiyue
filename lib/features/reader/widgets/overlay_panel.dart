import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';

/// Full-surface panel frame for narrow layouts: a title row with a close
/// button above the panel's own content. Mirrors the side panel's role while
/// keeping the whole width/height available. Used whenever the window is too
/// narrow for a side column -- on a phone and on a narrow desktop window
/// alike, so it carries no platform logic.
class OverlayPanel extends StatelessWidget {
  const OverlayPanel({
    super.key,
    required this.title,
    required this.onClose,
    required this.child,
    this.floating = false,
  });

  final String title;
  final VoidCallback onClose;
  final Widget child;

  /// Rounded, elevated surface for a floating tablet panel. The phone's
  /// full-surface overlay keeps the original radius-0 chrome.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              IconButton(
                tooltip: '关闭',
                icon: const Icon(LucideIcons.x, size: 20),
                onPressed: onClose,
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          color: spec?.hairline ?? theme.colorScheme.outlineVariant,
        ),
        Expanded(child: child),
      ],
    );
    if (floating) {
      return AppGlassSurface(
        key: const Key('overlay-panel'),
        layer: AppGlassLayer.shell,
        radius: spec?.panelRadius,
        blur: true,
        border: true,
        shadow: true,
        child: Material(type: MaterialType.transparency, child: body),
      );
    }
    if (spec?.glass != null) {
      return AppGlassSurface(
        key: const Key('overlay-panel'),
        layer: AppGlassLayer.shell,
        radius: 0,
        blur: true,
        border: false,
        shadow: false,
        child: Material(type: MaterialType.transparency, child: body),
      );
    }
    return Container(
      key: const Key('overlay-panel'),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerLow),
      child: body,
    );
  }
}
