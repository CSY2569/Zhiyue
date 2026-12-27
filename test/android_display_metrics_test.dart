import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/platform/android/android_host.dart';

void main() {
  testWidgets('display metric changes notify the calibration callback', (
    tester,
  ) async {
    var calls = 0;
    const AndroidPlatformHost().listenForDisplayChanges(() => calls++);
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pump();

    tester.binding.handleMetricsChanged();
    await tester.pump();
    expect(calls, greaterThan(0));
    final seen = calls;

    // A keyboard opening changes insets but not the view's physical size/DPR.
    tester.binding.handleMetricsChanged();
    await tester.pump();
    expect(calls, seen, reason: 'same display metrics must not retrigger');

    tester.view.physicalSize = const Size(1600, 1200);
    tester.binding.handleMetricsChanged();
    await tester.pump();
    expect(calls, greaterThan(seen), reason: 'rotation must refresh');
  });
}
