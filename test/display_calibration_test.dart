import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/platform/display_metrics.dart';

import 'helpers/display_calibration.dart';
import 'helpers/fake_settings.dart';

const _storeKey = 'reader_display_calibration_v1';

void main() {
  test('initializes from automatic DPI and falls back to 96', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(
        id: 'aoc',
        logicalWidth: 2560,
        logicalHeight: 1440,
        physicalWidthMm: 600,
        physicalHeightMm: 340,
      ),
    );
    final store = FakeDisplayCalibrationStore();
    final c = DisplayCalibrationController(source: source, store: store);
    await c.initialize();
    expect(c.state.ready, isTrue);
    expect(c.state.autoAvailable, isTrue);
    expect(c.state.baseLppi, closeTo(108.37, 0.1));
    expect(c.state.manualOverride, isFalse);

    source.metrics = null;
    final fallback = DisplayCalibrationController(source: source, store: store);
    await fallback.initialize();
    expect(fallback.state.baseLppi, 96);
    expect(fallback.state.autoAvailable, isFalse);
  });

  test('loads and applies per-monitor overrides', () async {
    final a = const MonitorMetrics(
      id: 'a',
      logicalWidth: 2560,
      logicalHeight: 1440,
    );
    final b = const MonitorMetrics(
      id: 'b',
      logicalWidth: 2048,
      logicalHeight: 1280,
    );
    final source = FakeMonitorMetricsSource(a);
    final store = FakeDisplayCalibrationStore({'a': 1.02, 'b': 0.98});
    final c = DisplayCalibrationController(source: source, store: store);
    await c.initialize();
    expect(c.state.manualOverride, isTrue);
    expect(c.state.multiplier, 1.02);
    source.metrics = b;
    await c.prepareForReader();
    expect(c.state.monitorId, 'b');
    expect(c.state.multiplier, 0.98);
  });

  test('saves and clears the manual multiplier', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final store = FakeDisplayCalibrationStore();
    final c = DisplayCalibrationController(source: source, store: store);
    await c.initialize();
    await c.saveManualMultiplier(1.005);
    expect(store.overrides['a'], 1.005);
    expect(c.state.manualOverride, isTrue);
    await c.clearManualMultiplier();
    expect(store.overrides.containsKey('a'), isFalse);
    expect(c.state.manualOverride, isFalse);
    expect(c.state.multiplier, 1.0);
  });

  test('a failed refresh keeps the last known calibration', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final c = DisplayCalibrationController(
      source: source,
      store: FakeDisplayCalibrationStore(),
    );
    await c.initialize();
    final before = c.state.k;
    source.error = StateError('display query failed');
    await c.refreshIfReady();
    expect(c.state.k, before);
  });

  test(
    'ensureReady initializes only once and prepareForReader awaits it',
    () async {
      final source = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
      );
      final c = DisplayCalibrationController(
        source: source,
        store: FakeDisplayCalibrationStore(),
      );
      await Future.wait([c.ensureReady(), c.ensureReady()]);
      expect(source.calls, 1);
      expect(c.state.ready, isTrue);

      final source2 = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'b', logicalWidth: 2560, logicalHeight: 1440),
      );
      final c2 = DisplayCalibrationController(
        source: source2,
        store: FakeDisplayCalibrationStore(),
      );
      await c2.prepareForReader();
      expect(c2.state.ready, isTrue);
      expect(c2.state.monitorId, 'b');
    },
  );

  test(
    'a failing initialization query marks automatic data unavailable',
    () async {
      final source = FakeMonitorMetricsSource(null)
        ..error = StateError('display query failed');
      final c = DisplayCalibrationController(
        source: source,
        store: FakeDisplayCalibrationStore(),
      );
      await c.initialize();
      expect(c.state.ready, isTrue);
      expect(c.state.autoAvailable, isFalse);
      expect(c.state.baseLppi, 96);
      expect(c.state.monitorId, 'default');
      expect(c.state.multiplier, 1.0);
    },
  );

  test('refreshIfReady is a no-op until initialization completes', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final c = DisplayCalibrationController(
      source: source,
      store: FakeDisplayCalibrationStore(),
    );
    await c.refreshIfReady();
    expect(source.calls, 0);
    expect(c.state.ready, isFalse);
  });

  test('invalid manual multipliers are ignored', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final store = FakeDisplayCalibrationStore();
    final c = DisplayCalibrationController(source: source, store: store);
    await c.initialize();
    await c.saveManualMultiplier(0);
    await c.saveManualMultiplier(-1);
    await c.saveManualMultiplier(double.nan);
    await c.saveManualMultiplier(double.infinity);
    expect(store.saves, 0);
    expect(c.state.manualOverride, isFalse);
  });

  test('providers wire the source and store', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final store = FakeDisplayCalibrationStore({'a': 1.05});
    final container = ProviderContainer(
      overrides: [
        monitorMetricsSourceProvider.overrideWithValue(source),
        displayCalibrationStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await container.read(displayCalibrationProvider.notifier).initialize();
    expect(container.read(displayCalibrationProvider).multiplier, 1.05);
  });

  group('SettingsDisplayCalibrationStore', () {
    test('round-trips valid overrides as versioned JSON', () async {
      final settings = FakeSettings();
      final store = SettingsDisplayCalibrationStore(settings);
      await store.saveOverrides({'a': 1.02, 'b': 0.98});

      final raw = settings.writes[_storeKey]!;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['version'], 1);
      expect(decoded['overrides'], {
        'a': {'multiplier': 1.02},
        'b': {'multiplier': 0.98},
      });
      expect(await store.loadOverrides(), {'a': 1.02, 'b': 0.98});
    });

    test('reads an empty map when the key is absent', () async {
      final store = SettingsDisplayCalibrationStore(FakeSettings());
      expect(await store.loadOverrides(), isEmpty);
    });

    test('corrupt JSON falls back to an empty map', () async {
      for (final raw in [
        'not-json',
        '[]',
        '{"version":1,"overrides":[]}',
        '{"version":2,"overrides":{"a":{"multiplier":1.02}}}',
      ]) {
        final store = SettingsDisplayCalibrationStore(
          FakeSettings({_storeKey: raw}),
        );
        expect(await store.loadOverrides(), isEmpty, reason: raw);
      }
    });

    test(
      'ignores non-positive, non-finite and non-numeric multipliers',
      () async {
        final settings = FakeSettings({
          _storeKey:
              '{"version":1,"overrides":{'
              '"good":{"multiplier":1.01},'
              '"zero":{"multiplier":0},'
              '"negative":{"multiplier":-2},'
              '"text":{"multiplier":"1.2"},'
              '"bool":{"multiplier":true},'
              '"missing":{},'
              '"list":[1.2],'
              '"infinite":{"multiplier":1e999}'
              '}}',
        });
        final store = SettingsDisplayCalibrationStore(settings);
        expect(await store.loadOverrides(), {'good': 1.01});
      },
    );

    test('drops invalid multipliers when saving', () async {
      final settings = FakeSettings();
      final store = SettingsDisplayCalibrationStore(settings);
      await store.saveOverrides({
        'good': 1.01,
        'zero': 0,
        'negative': -0.5,
        'nan': double.nan,
        'infinity': double.infinity,
      });
      final decoded =
          jsonDecode(settings.writes[_storeKey]!) as Map<String, dynamic>;
      expect(decoded['version'], 1);
      expect(decoded['overrides'], {
        'good': {'multiplier': 1.01},
      });
    });
  });
}
