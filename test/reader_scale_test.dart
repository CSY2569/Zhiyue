import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/features/reader/providers/reader_scale.dart';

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
}
