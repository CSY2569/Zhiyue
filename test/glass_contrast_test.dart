import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';

Color _blend(Color fg, Color bg) {
  final a = fg.a;
  return Color.from(
    alpha: 1,
    red: fg.r * a + bg.r * (1 - a),
    green: fg.g * a + bg.g * (1 - a),
    blue: fg.b * a + bg.b * (1 - a),
  );
}

double _luminance(Color c) {
  double lin(double v) => v <= 0.04045
      ? v / 12.92
      : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    test('${brightness.name}: glass text meets contrast floors', () {
      final colors = SkinColors.of(AppSkin.glass, brightness);
      final glass = colors.glass!;
      // Composite the strongest aura, then the glass shells over it.
      final aura = _blend(
        glass.auraGlowB,
        _blend(glass.auraGlowA, glass.auraBase),
      );
      final shell = _blend(glass.shellFill, aura);
      final card = _blend(glass.cardFill, aura);
      final label = brightness.name;

      expect(_contrast(colors.text, shell), greaterThanOrEqualTo(4.5),
          reason: '$label body text on shell');
      expect(_contrast(colors.text, card), greaterThanOrEqualTo(4.5),
          reason: '$label body text on card');
      expect(_contrast(colors.accent, shell), greaterThanOrEqualTo(4.5),
          reason: '$label accent text on shell');
      expect(_contrast(colors.accent, card), greaterThanOrEqualTo(4.5),
          reason: '$label accent text on card');
      expect(_contrast(colors.muted, card), greaterThanOrEqualTo(4.5),
          reason: '$label muted text on card');
      expect(_contrast(colors.error, card), greaterThanOrEqualTo(4.5),
          reason: '$label error text on card');
      expect(_contrast(colors.onAccent, colors.accent),
          greaterThanOrEqualTo(4.5),
          reason: '$label onAccent on accent');
      expect(_contrast(colors.onAccentContainer, colors.accentContainer),
          greaterThanOrEqualTo(4.5),
          reason: '$label onAccentContainer on accentContainer');
    });
  }
}
