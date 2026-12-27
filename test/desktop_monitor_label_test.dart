import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/platform/desktop/desktop_host.dart';

void main() {
  test('formats Windows display device names as display numbers', () {
    expect(desktopMonitorLabel(r'\\.\DISPLAY1', 0), '显示器 1');
    expect(desktopMonitorLabel(r'\\.\DISPLAY12', 3), '显示器 12');
  });

  test('keeps friendly names and numbers empty names by position', () {
    expect(desktopMonitorLabel('AOC Q27G2S', 0), 'AOC Q27G2S');
    expect(desktopMonitorLabel('  ', 2), '显示器 3');
    expect(desktopMonitorLabel('unknown', 1), '显示器 2');
  });
}
