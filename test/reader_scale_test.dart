import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/reader/providers/reader_scale.dart';
import 'package:rbwa/features/reader/zoom_levels.dart';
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

  group('fitWidthZoom', () {
    test('leaves at least 5 logical pixels on each side', () {
      final zoom = fitWidthZoom(viewportWidth: 500, pageWidthPt: 400, k: 2);
      expect(zoom, closeTo(0.6125, 1e-9));
      final displayWidth = 400 * 2 * zoom;
      expect(displayWidth, closeTo(490, 1e-9));
      expect((500 - displayWidth) / 2, closeTo(5, 1e-9));
      expect(kReaderFitMargin, 5);
    });

    test('can enlarge a small page and clamps to the reader range', () {
      expect(
        fitWidthZoom(viewportWidth: 900, pageWidthPt: 400, k: 2),
        closeTo(1.1125, 1e-9),
      );
      expect(fitWidthZoom(viewportWidth: 1000, pageWidthPt: 200, k: 1), 4.0);
      expect(fitWidthZoom(viewportWidth: 20, pageWidthPt: 400, k: 2), 0.1);
    });

    test('invalid inputs fall back to the default zoom', () {
      expect(fitWidthZoom(viewportWidth: 0, pageWidthPt: 400, k: 2), 1.0);
      expect(fitWidthZoom(viewportWidth: 500, pageWidthPt: 0, k: 2), 1.0);
      expect(fitWidthZoom(viewportWidth: 500, pageWidthPt: 400, k: 0), 1.0);
    });
  });
}
