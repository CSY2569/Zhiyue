import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';

/// Unified panel surface: 16 radius, `surfaceContainerLow` fill, hairline
/// border and the shared panel shadow.
///
/// The shadow and fill live on the outer [DecoratedBox] so the inner
/// [ClipRRect] does not clip them; the child is clipped to the rounded shape.
///
/// The hairline is painted as a **foreground** decoration inside the clip, not
/// on the background fill. Opaque children (the reader sidebars and AI panel
/// fill themselves with `surfaceContainerLow`) would otherwise cover a
/// background border completely. Keeping the transparent [Material] inside the
/// foreground decoration also means the hairline stays above any ink the child
/// paints.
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
    final borderColor = spec?.hairline ?? theme.colorScheme.outlineVariant;

    Widget content = Material(type: MaterialType.transparency, child: child);
    if (spec?.glass != null) {
      return AppGlassSurface(
        layer: AppGlassLayer.shell,
        radius: radius ?? spec!.panelRadius,
        blur: false,
        shadow: shadow,
        border: border,
        child: content,
      );
    }
    if (border) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: r,
          border: Border.all(color: borderColor),
        ),
        child: content,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? theme.colorScheme.surfaceContainerLow,
        borderRadius: r,
        boxShadow: shadow ? (spec?.panelShadow ?? const <BoxShadow>[]) : const [],
      ),
      child: ClipRRect(borderRadius: r, child: content),
    );
  }
}
