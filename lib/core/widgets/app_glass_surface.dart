import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/app_skin.dart';

/// Which glass token layer a surface uses: shell (panels, bars, cards that
/// float over dynamic content) or card (static cards over the aura canvas).
enum AppGlassLayer { shell, card }

/// Shared surface for the glass skin. Only the glass skin draws glass; every
/// other skin falls back to the same flat `DecoratedBox` it used before, so
/// A/B/C keep their exact colors, radii, borders and shadows.
///
/// The shell layer may blur whatever is behind it (`blur: true`); the card
/// layer never blurs (its `cardBlurSigma` is 0) because it sits on the static
/// aura canvas.
class AppGlassSurface extends StatelessWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    this.layer = AppGlassLayer.shell,
    this.radius,
    this.blur = true,
    this.border = true,
    this.highlight = true,
    this.shadow = true,
    this.planeColor,
    this.planeBorderColor,
    this.planeShadow,
    this.padding,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final AppGlassLayer layer;

  /// Overrides the layer's radius token (shell: panelRadius, card: cardRadius).
  final double? radius;

  /// Whether the glass skin blurs the backdrop on the shell layer.
  final bool blur;
  final bool border;
  final bool highlight;
  final bool shadow;

  /// Plane (non-glass) surface tokens. Defaults to the skin's
  /// surfaceContainerLow/cardColor, hairline and panel/card shadow.
  final Color? planeColor;
  final Color? planeBorderColor;
  final List<BoxShadow>? planeShadow;
  final EdgeInsetsGeometry? padding;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final glass = spec?.glass;
    final isShell = layer == AppGlassLayer.shell;
    final r = BorderRadius.circular(
      radius ??
          (isShell ? (spec?.panelRadius ?? 24) : (spec?.cardRadius ?? 18)),
    );

    if (glass == null) {
      final bg = planeColor ??
          (isShell
              ? theme.colorScheme.surfaceContainerLow
              : (spec?.cardColor ?? theme.colorScheme.surfaceContainerHighest));
      final bc =
          planeBorderColor ?? (spec?.hairline ?? theme.colorScheme.outlineVariant);
      final shadows = shadow
          ? (planeShadow ??
              (isShell
                  ? (spec?.panelShadow ?? const <BoxShadow>[])
                  : (spec?.cardShadow ?? const <BoxShadow>[])))
          : const <BoxShadow>[];
      return DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: r,
          border: border ? Border.all(color: bc) : null,
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: r,
          clipBehavior: clipBehavior,
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      );
    }

    final fill = isShell ? glass.shellFill : glass.cardFill;
    final bc = isShell ? glass.shellBorder : glass.cardBorder;
    final hl = isShell ? glass.shellHighlight : glass.cardHighlight;
    final sigma = blur ? (isShell ? glass.shellBlurSigma : glass.cardBlurSigma) : 0.0;
    final shadows = shadow
        ? (planeShadow ??
            (spec != null
                ? (isShell ? spec.panelShadow : spec.cardShadow)
                : const <BoxShadow>[]))
        : const <BoxShadow>[];

    Widget content = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: r,
        border: border ? Border.all(color: bc) : null,
        gradient: highlight
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [hl, hl.withValues(alpha: 0)],
                stops: const [0, 0.45],
              )
            : null,
      ),
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );

    Widget body = DecoratedBox(
      decoration: BoxDecoration(color: fill, borderRadius: r),
      child: ClipRRect(
        borderRadius: r,
        clipBehavior: clipBehavior,
        child: content,
      ),
    );
    if (sigma > 0) {
      body = ClipRRect(
        borderRadius: r,
        clipBehavior: clipBehavior,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: body,
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: shadows),
      child: body,
    );
  }
}

/// Static glow canvas behind the glass skin's shell pages. It never animates
/// and never blurs; it only gives the translucent glass something to reveal.
/// Returns [child] untouched for the opaque skins.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glass = Theme.of(context).extension<SkinSpec>()?.glass;
    if (glass == null) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: glass.auraBase),
        _Glow(
          color: glass.auraGlowA,
          center: const Alignment(-0.85, -0.95),
          radius: 1.35,
        ),
        _Glow(
          color: glass.auraGlowB,
          center: const Alignment(1.0, 0.85),
          radius: 1.25,
        ),
        child,
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.center, required this.radius});

  final Color color;
  final AlignmentGeometry center;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: center,
          radius: radius,
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}
