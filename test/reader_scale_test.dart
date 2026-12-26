import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/reader/providers/reader_scale.dart';
import 'package:rbwa/platform/display_metrics.dart';

import 'helpers/display_calibration.dart';
import 'helpers/widget_harness.dart';

void main() {
  test('display scale couples user zoom with the monitor K', () {
    final container = ProviderContainer(
      overrides: [
        seededViewer(const ViewerState(zoom: 1.5, loading: false)),
        seededDisplayCalibration(k: 2.0),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(readerDisplayScaleProvider), 3.0);
    expect(container.read(readerMaxRenderScaleProvider), 8.0);
    container.read(viewerProvider.notifier).setZoom(2.0);
    expect(container.read(readerDisplayScaleProvider), 4.0);
  });

  test('max render scale follows a monitor calibration change', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(
        id: 'a',
        logicalWidth: 2560,
        logicalHeight: 1440,
        physicalWidthMm: 600,
        physicalHeightMm: 340,
      ),
    );
    final container = ProviderContainer(
      overrides: [
        seededViewer(const ViewerState(zoom: 1.0, loading: false)),
        monitorMetricsSourceProvider.overrideWithValue(source),
        displayCalibrationStoreProvider.overrideWithValue(
          FakeDisplayCalibrationStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    final calibration = container.read(displayCalibrationProvider.notifier);
    await calibration.initialize();
    final first = container.read(readerMaxRenderScaleProvider);
    expect(
      first,
      closeTo(4.0 * container.read(displayCalibrationProvider).k, 1e-9),
    );

    source.metrics = const MonitorMetrics(
      id: 'b',
      logicalWidth: 1920,
      logicalHeight: 1080,
      physicalWidthMm: 600,
      physicalHeightMm: 340,
    );
    await calibration.refreshIfReady();

    final second = container.read(readerMaxRenderScaleProvider);
    expect(
      second,
      closeTo(4.0 * container.read(displayCalibrationProvider).k, 1e-9),
    );
    expect(second, isNot(closeTo(first, 1e-9)));
  });
}
