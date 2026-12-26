import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/platform/display_metrics.dart';

DisplayCalibrationState readyCalibrationState({
  double k = 1.0,
  String monitorId = 'test-display',
  String monitorLabel = 'Test Display',
}) => DisplayCalibrationState(
  ready: true,
  autoAvailable: true,
  baseLppi: 72.0 * k,
  monitorId: monitorId,
  monitorLabel: monitorLabel,
);

Override seededDisplayCalibration({double k = 1.0}) =>
    displayCalibrationProvider.overrideWith(
      (ref) => DisplayCalibrationController.seeded(readyCalibrationState(k: k)),
    );

class FakeMonitorMetricsSource implements MonitorMetricsSource {
  FakeMonitorMetricsSource(this.metrics);
  MonitorMetrics? metrics;
  Object? error;
  int calls = 0;

  @override
  Future<MonitorMetrics?> current() async {
    calls++;
    if (error != null) throw error!;
    return metrics;
  }
}

class FakeDisplayCalibrationStore implements DisplayCalibrationStore {
  FakeDisplayCalibrationStore([Map<String, double>? overrides])
    : overrides = {...?overrides};
  Map<String, double> overrides;
  Object? loadError;
  Object? saveError;
  int loads = 0;
  int saves = 0;

  @override
  Future<Map<String, double>> loadOverrides() async {
    loads++;
    if (loadError != null) throw loadError!;
    return {...overrides};
  }

  @override
  Future<void> saveOverrides(Map<String, double> value) async {
    if (saveError != null) throw saveError!;
    overrides = {...value};
    saves++;
  }
}
