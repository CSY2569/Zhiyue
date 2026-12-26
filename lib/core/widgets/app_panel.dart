import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/app_skin.dart';

/// Unified panel surface: 16 radius, `surfaceContainerLow` fill, hairline
/// border and the shared panel shadow.
///
/// The shadow lives on the outer [DecoratedBox] so the inner [ClipRRect] does
/// not clip it; the child is clipped to the rounded shape.
///
/// The child sits on a transparent [Material] inside the clip, so tappable
/// descendants ([ListTile], [InkWell], ...) get an ink surface and satisfy
/// Flutter's "No Material widget found" assertion without every caller adding
/// its own workaround.
class AppPanel extends StatelessWidget {
  const AppPanel({
    super.key,
    required this.child,
    this.color,
    this.radius,
    this.shadow = true,
    this.border = true,
  });

  final Widget child;
  final Color? color;
  final double? radius;
  final bool shadow;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final r = BorderRadius.circular(radius ?? spec?.panelRadius ?? 16);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? theme.colorScheme.surfaceContainerLow,
        borderRadius: r,
        border: border
            ? Border.all(
                color: spec?.hairline ?? theme.colorScheme.outlineVariant,
              )
            : null,
        boxShadow: shadow ? (spec?.panelShadow ?? const <BoxShadow>[]) : const [],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}
