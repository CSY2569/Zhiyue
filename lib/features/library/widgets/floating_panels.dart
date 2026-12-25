import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';

/// The app's floating-panel shell.
///
/// The reference design is not an edge-to-edge window: two rounded panels
/// (navigation / content) float over the page background with a narrow gutter
/// between them, so the window reads as layered paper rather than one flat
/// sheet. This widget only draws that structure -- the panels themselves are
/// supplied by the caller.
///
/// On phones there is no room for two panels: the navigation becomes a drawer
/// and the content panel fills the screen (still inset by [phoneGap]).
class FloatingPanels extends StatelessWidget {
  const FloatingPanels({
    super.key,
    required this.background,
    this.side,
    required this.content,
    this.sideWidth = 224,
    this.gap = 8,
    this.radius,
    this.phone = false,
  });

  /// Page colour behind the panels.
  final Color background;

  /// Side panel; null on phones or when collapsed.
  final Widget? side;
  final double sideWidth;
  final Widget content;

  /// Gutter between / around the panels.
  final double gap;

  /// Panel corner radius; null falls back to the skin's panel radius.
  final double? radius;

  final bool phone;

  @override
  Widget build(BuildContext context) {
    final spec = Theme.of(context).extension<SkinSpec>();
    final panelRadius = radius ?? spec?.panelRadius ?? Golden.radiusPanel;
    final shadow =
        phone ? const <BoxShadow>[] : (spec?.panelShadow ?? const <BoxShadow>[]);
    Widget panel(Widget child, double r) {
      final corners = BorderRadius.circular(r);
      return DecoratedBox(
        decoration: BoxDecoration(borderRadius: corners, boxShadow: shadow),
        child: ClipRRect(borderRadius: corners, child: child),
      );
    }

    return ColoredBox(
      color: background,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(phone ? 0 : gap),
          child: side == null
              ? panel(content, phone ? 0 : panelRadius)
              : Row(
                  children: [
                    SizedBox(
                      width: sideWidth,
                      child: panel(side!, panelRadius),
                    ),
                    SizedBox(width: gap),
                    Expanded(
                      child: panel(content, panelRadius),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Rounded panel surface used by both the side and content panels.
class PanelSurface extends StatelessWidget {
  const PanelSurface({
    super.key,
    required this.child,
    this.color,
    this.radius,
    this.border = true,
  });

  final Widget child;
  final Color? color;
  /// Panel corner radius; null falls back to the skin's panel radius.
  final double? radius;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spec = theme.extension<SkinSpec>();
    final panelRadius = radius ?? spec?.panelRadius ?? Golden.radiusPanel;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(panelRadius),
        border: border
            ? Border.all(color: spec?.hairline ?? scheme.outlineVariant)
            : null,
      ),
      child: child,
    );
  }
}
