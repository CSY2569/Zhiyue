import 'dart:async';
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

  test(
    'a save does not apply the old monitor after the window moves',
    () async {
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
      final store = _GatedSaveStore({'a': 1.02, 'b': 0.98});
      final c = DisplayCalibrationController(source: source, store: store);
      await c.initialize();

      final save = c.saveManualMultiplier(1.05);
      await store.saveStarted.future;
      source.metrics = b;
      await c.refreshIfReady();
      expect(c.state.monitorId, 'b');

      store.saveGate.complete();
      expect(await save, isTrue);
      expect(store.overrides, {'a': 1.05, 'b': 0.98});
      expect(c.state.monitorId, 'b');
      expect(c.state.multiplier, 0.98);
      expect(c.state.manualOverride, isTrue);
    },
  );

  test(
    'a clear does not apply the old monitor after the window moves',
    () async {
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
      final store = _GatedSaveStore({'a': 1.02, 'b': 0.98});
      final c = DisplayCalibrationController(source: source, store: store);
      await c.initialize();

      final clear = c.clearManualMultiplier();
      await store.saveStarted.future;
      source.metrics = b;
      await c.refreshIfReady();
      expect(c.state.monitorId, 'b');

      store.saveGate.complete();
      expect(await clear, isTrue);
      expect(store.overrides, {'b': 0.98});
      expect(c.state.monitorId, 'b');
      expect(c.state.multiplier, 0.98);
      expect(c.state.manualOverride, isTrue);
    },
  );

  test(
    'a monitor move uses the new monitor auto state when it has no override',
    () async {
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
      final store = _GatedSaveStore({'a': 1.02});
      final c = DisplayCalibrationController(source: source, store: store);
      await c.initialize();

      final save = c.saveManualMultiplier(1.05);
      await store.saveStarted.future;
      source.metrics = b;
      await c.refreshIfReady();
      expect(c.state.monitorId, 'b');

      store.saveGate.complete();
      expect(await save, isTrue);
      expect(store.overrides, {'a': 1.05});
      expect(c.state.monitorId, 'b');
      expect(c.state.multiplier, 1.0);
      expect(c.state.manualOverride, isFalse);
    },
  );

  test('saves and clears the manual multiplier', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final store = FakeDisplayCalibrationStore();
    final c = DisplayCalibrationController(source: source, store: store);
    await c.initialize();
    expect(await c.saveManualMultiplier(1.005), isTrue);
    expect(store.overrides['a'], 1.005);
    expect(c.state.manualOverride, isTrue);
    expect(await c.clearManualMultiplier(), isTrue);
    expect(store.overrides.containsKey('a'), isFalse);
    expect(c.state.manualOverride, isFalse);
    expect(c.state.multiplier, 1.0);
  });

  test(
    'a save before initialization loads stored overrides before writing',
    () async {
      final source = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
      );
      final store = FakeDisplayCalibrationStore({'b': 0.98, 'c': 1.01});
      final c = DisplayCalibrationController(source: source, store: store);
      expect(c.state.ready, isFalse);

      expect(await c.saveManualMultiplier(1.05), isTrue);

      expect(store.overrides, {'b': 0.98, 'c': 1.01, 'a': 1.05});
      expect(store.loads, 1);
      expect(c.state.ready, isTrue);
      expect(c.state.monitorId, 'a');
      expect(c.state.manualOverride, isTrue);
      expect(c.state.multiplier, 1.05);
    },
  );

  test(
    'a clear before initialization loads stored overrides before writing',
    () async {
      final source = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
      );
      final store = FakeDisplayCalibrationStore({'a': 1.02, 'b': 0.98});
      final c = DisplayCalibrationController(source: source, store: store);
      expect(c.state.ready, isFalse);

      expect(await c.clearManualMultiplier(), isTrue);

      expect(store.overrides, {'b': 0.98});
      expect(store.loads, 1);
      expect(c.state.ready, isTrue);
      expect(c.state.monitorId, 'a');
      expect(c.state.manualOverride, isFalse);
      expect(c.state.multiplier, 1.0);
    },
  );

  test(
    'a save before initialization refuses to write when the load fails',
    () async {
      final source = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
      );
      final store = FakeDisplayCalibrationStore({'a': 1.02, 'b': 0.98})
        ..loadError = StateError('settings read failed');
      final c = DisplayCalibrationController(source: source, store: store);

      expect(await c.saveManualMultiplier(1.05), isFalse);

      expect(store.saves, 0);
      expect(store.overrides, {'a': 1.02, 'b': 0.98});
      expect(c.state.ready, isTrue);
      expect(c.state.manualOverride, isFalse);
      expect(c.state.multiplier, 1.0);
    },
  );

  test('a save joins in-flight initialization before writing', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final store = _GatedLoadStore({'b': 0.98});
    final c = DisplayCalibrationController(source: source, store: store);

    final initialization = c.initialize();
    final save = c.saveManualMultiplier(1.05);
    await Future<void>.delayed(Duration.zero);
    // The startup read is still pending, so nothing may be written yet.
    expect(c.state.ready, isFalse);
    expect(store.saves, 0);
    expect(store.overrides, {'b': 0.98});

    store.loadGate.complete();
    await initialization;
    expect(await save, isTrue);
    expect(store.overrides, {'b': 0.98, 'a': 1.05});
    expect(c.state.ready, isTrue);
    expect(c.state.monitorId, 'a');
    expect(c.state.manualOverride, isTrue);
    expect(c.state.multiplier, 1.05);
  });

  test('overlapping save and clear are written one at a time', () async {
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final store = _SlowSaveStore({'b': 0.98});
    final c = DisplayCalibrationController(source: source, store: store);
    await c.initialize();

    final save = c.saveManualMultiplier(1.05);
    final clear = c.clearManualMultiplier();
    await Future<void>.delayed(Duration.zero);
    expect(store.saves, 0);
    expect(store.maxInFlight, 1);

    store.saveGate.complete();
    expect(await save, isTrue);
    expect(await clear, isTrue);
    expect(store.maxInFlight, 1);
    expect(store.saves, 2);
    expect(store.overrides, {'b': 0.98});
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
    expect(await c.saveManualMultiplier(0), isFalse);
    expect(await c.saveManualMultiplier(-1), isFalse);
    expect(await c.saveManualMultiplier(double.nan), isFalse);
    expect(await c.saveManualMultiplier(double.infinity), isFalse);
    expect(store.saves, 0);
    expect(c.state.manualOverride, isFalse);
  });

  test(
    'a read failure refuses to overwrite other monitors on save and clear',
    () async {
      final source = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
      );
      final store = FakeDisplayCalibrationStore({'a': 1.02, 'b': 0.98})
        ..loadError = StateError('settings read failed');
      final c = DisplayCalibrationController(source: source, store: store);
      await c.initialize();
      expect(c.state.ready, isTrue);
      expect(c.state.manualOverride, isFalse);

      expect(await c.saveManualMultiplier(1.05), isFalse);
      expect(store.saves, 0);
      expect(store.overrides, {'a': 1.02, 'b': 0.98});
      expect(c.state.manualOverride, isFalse);
      expect(c.state.multiplier, 1.0);

      expect(await c.clearManualMultiplier(), isFalse);
      expect(store.saves, 0);
      expect(store.overrides, {'a': 1.02, 'b': 0.98});
      expect(c.state.manualOverride, isFalse);
      expect(c.state.multiplier, 1.0);
    },
  );

  test(
    'a transient read failure retries the load before merging a save',
    () async {
      final source = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
      );
      final store = FakeDisplayCalibrationStore({'a': 1.02, 'b': 0.98})
        ..loadError = StateError('settings read failed');
      final c = DisplayCalibrationController(source: source, store: store);
      await c.initialize();
      expect(store.loads, 1);

      store.loadError = null;
      expect(await c.saveManualMultiplier(1.05), isTrue);
      expect(store.loads, 2);
      expect(store.overrides, {'a': 1.05, 'b': 0.98});
      expect(c.state.manualOverride, isTrue);
      expect(c.state.multiplier, 1.05);
    },
  );

  test(
    'a write failure is reported and leaves the calibration unchanged',
    () async {
      final source = FakeMonitorMetricsSource(
        const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
      );
      final store = FakeDisplayCalibrationStore({'a': 1.02, 'b': 0.98});
      final c = DisplayCalibrationController(source: source, store: store);
      await c.initialize();
      store.saveError = StateError('settings write failed');

      expect(await c.saveManualMultiplier(1.05), isFalse);
      expect(c.state.multiplier, 1.02);
      expect(c.state.manualOverride, isTrue);
      expect(store.overrides, {'a': 1.02, 'b': 0.98});

      expect(await c.clearManualMultiplier(), isFalse);
      expect(c.state.multiplier, 1.02);
      expect(c.state.manualOverride, isTrue);
      expect(store.overrides, {'a': 1.02, 'b': 0.98});
    },
  );

  test('a failed save does not leak into a later successful write', () async {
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

    store.saveError = StateError('settings write failed');
    expect(await c.saveManualMultiplier(1.05), isFalse);
    store.saveError = null;

    source.metrics = b;
    await c.refreshIfReady();
    expect(await c.clearManualMultiplier(), isTrue);
    expect(store.overrides, {'a': 1.02});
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

  test('controller does not rewrite settings it could not read', () async {
    final settings = _ControlledSettings(
      seed: {
        _storeKey:
            '{"version":1,"overrides":{'
            '"a":{"multiplier":1.02},"b":{"multiplier":0.98}}}',
      },
      strictReadError: StateError('settings read failed'),
    );
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final c = DisplayCalibrationController(
      source: source,
      store: SettingsDisplayCalibrationStore(settings),
    );
    await c.initialize();
    expect(await c.saveManualMultiplier(1.05), isFalse);
    expect(await c.clearManualMultiplier(), isFalse);
    expect(settings.writes, isEmpty);
    expect(c.state.multiplier, 1.0);
    expect(c.state.manualOverride, isFalse);
  });

  test('an unsupported calibration document version blocks writes', () async {
    final settings = _ControlledSettings(
      seed: {_storeKey: '{"version":2,"overrides":{"a":{"multiplier":1.02}}}'},
    );
    final source = FakeMonitorMetricsSource(
      const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
    );
    final c = DisplayCalibrationController(
      source: source,
      store: SettingsDisplayCalibrationStore(settings),
    );
    await c.initialize();
    expect(c.state.ready, isTrue);
    expect(c.state.manualOverride, isFalse);

    expect(await c.saveManualMultiplier(1.05), isFalse);
    expect(await c.clearManualMultiplier(), isFalse);
    expect(settings.writes, isEmpty);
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
      for (final raw in ['not-json', '[]', '{"version":1,"overrides":[]}']) {
        final store = SettingsDisplayCalibrationStore(
          FakeSettings({_storeKey: raw}),
        );
        expect(await store.loadOverrides(), isEmpty, reason: raw);
      }
    });

    test('an unsupported document version is unreadable', () async {
      final settings = FakeSettings({
        _storeKey: '{"version":2,"overrides":{"a":{"multiplier":1.02}}}',
      });
      final store = SettingsDisplayCalibrationStore(settings);
      await expectLater(
        store.loadOverrides(),
        throwsA(isA<DisplayCalibrationLoadException>()),
      );
    });

    test('a present but null document version is unreadable', () async {
      final settings = FakeSettings({
        _storeKey: '{"version":null,"overrides":{"a":{"multiplier":1.02}}}',
      });
      final store = SettingsDisplayCalibrationStore(settings);
      await expectLater(
        store.loadOverrides(),
        throwsA(isA<DisplayCalibrationLoadException>()),
      );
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

    test(
      'surfaces a settings read failure instead of returning empty',
      () async {
        final settings = _ControlledSettings(
          seed: {
            _storeKey: '{"version":1,"overrides":{"b":{"multiplier":0.98}}}',
          },
          strictReadError: StateError('settings db unavailable'),
        );
        final store = SettingsDisplayCalibrationStore(settings);
        await expectLater(
          store.loadOverrides(),
          throwsA(isA<DisplayCalibrationLoadException>()),
        );
      },
    );

    test('surfaces a settings write failure', () async {
      for (final settings in [
        _ControlledSettings(writeError: StateError('settings db unavailable')),
        _ControlledSettings(writeResult: 0),
      ]) {
        final store = SettingsDisplayCalibrationStore(settings);
        await expectLater(
          store.saveOverrides({'a': 1.02}),
          throwsA(isA<DisplayCalibrationSaveException>()),
        );
      }
    });
  });
}

/// [FakeDisplayCalibrationStore] that holds saves open until released.
class _GatedSaveStore extends FakeDisplayCalibrationStore {
  _GatedSaveStore([super.overrides]);

  final Completer<void> saveStarted = Completer<void>();
  final Completer<void> saveGate = Completer<void>();

  @override
  Future<void> saveOverrides(Map<String, double> value) async {
    if (!saveStarted.isCompleted) saveStarted.complete();
    await saveGate.future;
    await super.saveOverrides(value);
  }
}

/// [FakeDisplayCalibrationStore] whose load is held open until released.
class _GatedLoadStore extends FakeDisplayCalibrationStore {
  _GatedLoadStore([super.overrides]);

  final Completer<void> loadGate = Completer<void>();

  @override
  Future<Map<String, double>> loadOverrides() async {
    await loadGate.future;
    return super.loadOverrides();
  }
}

/// [FakeDisplayCalibrationStore] that holds its first save open so overlapping
/// writes would show up as concurrent calls.
class _SlowSaveStore extends FakeDisplayCalibrationStore {
  _SlowSaveStore([super.overrides]);

  final Completer<void> saveGate = Completer<void>();
  int inFlight = 0;
  int maxInFlight = 0;

  @override
  Future<void> saveOverrides(Map<String, double> value) async {
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    try {
      if (saves == 0) await saveGate.future;
      await super.saveOverrides(value);
    } finally {
      inFlight--;
    }
  }
}

/// [FakeSettings] with injectable read/write failures and write return value.
class _ControlledSettings extends FakeSettings {
  _ControlledSettings({
    Map<String, String>? seed,
    this.strictReadError,
    this.writeError,
    this.writeResult = 1,
  }) : super(seed);

  final Object? strictReadError;
  final Object? writeError;
  final int writeResult;

  @override
  Future<String?> getSettingStrict(String key) async {
    final error = strictReadError;
    if (error != null) throw error;
    return super.getSettingStrict(key);
  }

  @override
  Future<int> setSetting(String key, String value) async {
    if (writeError != null) throw writeError!;
    if (writeResult != 1) return writeResult;
    return super.setSetting(key, value);
  }
}
