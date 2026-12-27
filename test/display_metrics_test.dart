import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rbwa/platform/display_metrics.dart';

void main() {
  test('uses the external monitor logical width/height for LPPI', () {
    const m = MonitorMetrics(
      id: 'aoc',
      label: 'AOC Q27G2S',
      logicalWidth: 2560,
      logicalHeight: 1440,
      physicalWidthMm: 600,
      physicalHeightMm: 340,
    );
    expect(m.logicalPpi, closeTo(108.37, 0.1));
    expect(210 / 25.4 * m.logicalPpi!, closeTo(896, 2));
  });

  test('rotation picks the physical width matching the logical width', () {
    const portrait = MonitorMetrics(
      id: 'p',
      logicalWidth: 1280,
      logicalHeight: 2048,
      physicalWidthMm: 330,
      physicalHeightMm: 210,
    );
    expect(portrait.logicalPpi, closeTo(1280 / (210 / 25.4), 0.01));
  });

  test('missing physical dimensions yield no automatic LPPI', () {
    const m = MonitorMetrics(
      id: 'fallback',
      logicalWidth: 1920,
      logicalHeight: 1080,
    );
    expect(m.logicalPpi, isNull);
  });

  test('platform map builds a stable id and label', () {
    final m = MonitorMetrics.fromPlatformMap({
      'logicalWidth': 2560.0,
      'logicalHeight': 1440.0,
      'physicalWidthMm': 600,
      'physicalHeightMm': 340,
      'manufacturer': ' AOC ',
      'model': ' Q27G2S ',
    })!;
    expect(m.id, 'AOC|Q27G2S|340x600');
    expect(m.label, 'AOC Q27G2S');
    expect(m.logicalPpi, closeTo(108.37, 0.1));
  });

  test('window overlap chooses the monitor with the largest intersection', () {
    final index = currentDisplayIndex(
      windowBounds: const Rect.fromLTWH(1800, 100, 800, 600),
      displayBounds: const [
        Rect.fromLTWH(0, 0, 1920, 1080),
        Rect.fromLTWH(1920, 0, 2560, 1440),
      ],
    );
    expect(index, 1);
  });
}
