import 'package:flutter/material.dart';

/// An [OutlineInputBorder] that paints a 3px translucent halo outside the
/// field's 1px accent border. The halo is part of the border because
/// Material's InputDecorationTheme has no box-shadow token.
class HaloOutlineInputBorder extends OutlineInputBorder {
  const HaloOutlineInputBorder({
    super.borderSide,
    super.borderRadius,
    super.gapPadding,
    required this.haloColor,
    this.haloWidth = 3,
  });

  final Color haloColor;
  final double haloWidth;

  @override
  HaloOutlineInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) =>
      HaloOutlineInputBorder(
        borderSide: borderSide ?? this.borderSide,
        borderRadius: borderRadius ?? this.borderRadius,
        gapPadding: gapPadding ?? this.gapPadding,
        haloColor: haloColor,
        haloWidth: haloWidth,
      );

  @override
  HaloOutlineInputBorder scale(double t) => HaloOutlineInputBorder(
        borderSide: borderSide.scale(t),
        borderRadius: borderRadius * t,
        gapPadding: gapPadding * t,
        haloColor: haloColor,
        haloWidth: haloWidth * t,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HaloOutlineInputBorder &&
          other.runtimeType == runtimeType &&
          other.haloColor == haloColor &&
          other.haloWidth == haloWidth &&
          super == other;

  @override
  int get hashCode =>
      Object.hash(runtimeType, super.hashCode, haloColor, haloWidth);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    if (haloWidth > 0 && haloColor.a > 0) {
      final inner = borderRadius.resolve(textDirection).toRRect(rect);
      final outer = inner.inflate(haloWidth);
      canvas.drawDRRect(outer, inner, Paint()..color = haloColor);
    }
    super.paint(
      canvas,
      rect,
      gapStart: gapStart,
      gapExtent: gapExtent,
      gapPercentage: gapPercentage,
      textDirection: textDirection,
    );
  }
}
