import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/platform/display_metrics.dart';
import 'package:rbwa/platform/platform_host.dart';

/// Logical PPI assumed when the platform cannot report the panel's physical
/// dimensions (for example a headless test display or Windows).
const double kFallbackLogicalPpi = 96;

/// The current display's physical-size calibration.
///
/// [baseLppi] is the automatic logical-PPI reading, or
/// [kFallbackLogicalPpi] when the platform cannot report it. [multiplier] is
/// the per-monitor manual correction (1.0 when there is no override).
/// [lppi] is the effective value and [k] converts a physical percentage
/// (100% = actual printed size) to the internal display scale.
class DisplayCalibrationState {
  const DisplayCalibrationState({
    this.ready = false,
    this.autoAvailable = false,
    this.baseLppi = kFallbackLogicalPpi,
    this.multiplier = 1.0,
    this.manualOverride = false,
    this.monitorId,
    this.monitorLabel,
  });

  /// Whether automatic data (and the stored overrides) have been loaded.
  final bool ready;

  /// Whether [baseLppi] is a real automatic reading rather than the fallback.
  final bool autoAvailable;

  /// Automatic logical pixels per inch for the current monitor.
  final double baseLppi;

  /// Manual correction applied on top of [baseLppi].
  final double multiplier;

  /// Whether the current monitor has a saved manual multiplier.
  final bool manualOverride;

  /// Stable identity of the monitor the values describe, if known.
  final String? monitorId;

  /// Human-readable monitor name for the calibration UI.
  final String? monitorLabel;

  /// Effective logical pixels per inch after manual calibration.
  double get lppi => baseLppi * multiplier;

  /// Scale factor from a physical percentage to internal display scale.
  double get k => lppi / 72.0;

  DisplayCalibrationState copyWith({
    bool? ready,
    bool? autoAvailable,
    double? baseLppi,
    double? multiplier,
    bool? manualOverride,
    String? monitorId,
    String? monitorLabel,
  }) => DisplayCalibrationState(
    ready: ready ?? this.ready,
    autoAvailable: autoAvailable ?? this.autoAvailable,
    baseLppi: baseLppi ?? this.baseLppi,
    multiplier: multiplier ?? this.multiplier,
    manualOverride: manualOverride ?? this.manualOverride,
    monitorId: monitorId ?? this.monitorId,
    monitorLabel: monitorLabel ?? this.monitorLabel,
  );
}

/// Reports the display the window is currently on.
abstract class MonitorMetricsSource {
  Future<MonitorMetrics?> current();
}

/// Reads the current display through the installed [PlatformHost].
class PlatformMonitorMetricsSource implements MonitorMetricsSource {
  const PlatformMonitorMetricsSource();

  @override
  Future<MonitorMetrics?> current() =>
      PlatformHost.current.currentMonitorMetrics();
}

/// Persists per-monitor manual multipliers.
///
/// A document with an unsupported version is unreadable: [loadOverrides]
/// throws [DisplayCalibrationLoadException] so a later save cannot replace
/// data written by a newer version. An absent or otherwise malformed document
/// still returns an empty map, matching the calibrated "no override" state. A
/// read failure is different and must be observable too: callers never mistake
/// "could not read the saved overrides" for "there are no saved overrides".
abstract class DisplayCalibrationStore {
  Future<Map<String, double>> loadOverrides();

  /// Replaces the whole override document. Throws
  /// [DisplayCalibrationSaveException] when the write did not happen.
  Future<void> saveOverrides(Map<String, double> value);
}

/// Thrown when the stored calibration document could not be read.
class DisplayCalibrationLoadException implements Exception {
  const DisplayCalibrationLoadException(this.cause);

  final Object cause;

  @override
  String toString() => 'DisplayCalibrationLoadException: $cause';
}

/// Thrown when the calibration document could not be written.
class DisplayCalibrationSaveException implements Exception {
  const DisplayCalibrationSaveException(this.cause);

  final Object cause;

  @override
  String toString() => 'DisplayCalibrationSaveException: $cause';
}

/// Stores manual multipliers in the settings KV table as
/// `{"version":1,"overrides":{"<monitorId>":{"multiplier":<positive>}}}`.
class SettingsDisplayCalibrationStore implements DisplayCalibrationStore {
  SettingsDisplayCalibrationStore(this._settings);

  final SettingsRepository _settings;

  static const _key = 'reader_display_calibration_v1';
  static const _documentVersion = 1;

  @override
  Future<Map<String, double>> loadOverrides() async {
    final String? raw;
    try {
      raw = await _settings.getSettingStrict(_key);
    } catch (error) {
      // Unlike the generic loadSetting helper, do not collapse a failed read
      // into "no settings": a later save would replace every other monitor's
      // saved override with an empty map.
      throw DisplayCalibrationLoadException(error);
    }
    if (raw == null) return const {};
    return _decode(raw);
  }

  @override
  Future<void> saveOverrides(Map<String, double> value) async {
    final overrides = <String, double>{};
    for (final entry in value.entries) {
      final multiplier = entry.value;
      if (!multiplier.isFinite || multiplier <= 0) continue;
      overrides[entry.key] = multiplier;
    }
    final encoded = jsonEncode({
      'version': _documentVersion,
      'overrides': {
        for (final entry in overrides.entries)
          entry.key: {'multiplier': entry.value},
      },
    });
    final int result;
    try {
      result = await _settings.setSetting(_key, encoded);
    } catch (error) {
      throw DisplayCalibrationSaveException(error);
    }
    // The Rust bridge reports a failed write as 0 instead of throwing.
    if (result != 1) {
      throw DisplayCalibrationSaveException(
        StateError('settings write returned $result'),
      );
    }
  }

  /// Decodes the stored JSON, dropping corrupt entries and any multiplier that
  /// is not a positive finite number.
  Map<String, double> _decode(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return const {};
    }
    if (decoded is! Map) return const {};
    final version = decoded['version'];
    if (version != null && version != _documentVersion) {
      // A future version may change the document shape. Do not collapse it to
      // an empty map: the next save would overwrite data this build does not
      // understand.
      throw DisplayCalibrationLoadException(
        UnsupportedError('unsupported calibration document version $version'),
      );
    }
    if (version == null) return const {};
    final overrides = decoded['overrides'];
    if (overrides is! Map) return const {};

    final result = <String, double>{};
    overrides.forEach((key, value) {
      if (key is! String || value is! Map) return;
      final multiplier = value['multiplier'];
      if (multiplier is! num) return;
      final parsed = multiplier.toDouble();
      if (!parsed.isFinite || parsed <= 0) return;
      result[key] = parsed;
    });
    return result;
  }
}

/// Loads the current monitor's automatic LPPI, applies its saved manual
/// multiplier, and refreshes both when the window or display changes.
class DisplayCalibrationController
    extends StateNotifier<DisplayCalibrationState> {
  DisplayCalibrationController({
    required MonitorMetricsSource source,
    required DisplayCalibrationStore store,
  }) : this._(source, store);

  DisplayCalibrationController._(this._source, this._store)
    : _overridesReadable = _store == null,
      super(const DisplayCalibrationState());

  /// A controller around a fixed state, for tests and screens that seed the
  /// calibration rather than reading the platform.
  DisplayCalibrationController.seeded(super.state)
    : _source = null,
      _store = null,
      _overridesReadable = true;

  final MonitorMetricsSource? _source;
  final DisplayCalibrationStore? _store;
  Future<void>? _initialization;
  Map<String, double> _overrides = const {};
  bool _overridesReadable;
  Future<void> _writeQueue = Future<void>.value();

  static const _queryTimeout = Duration(milliseconds: 700);

  /// Completes initialization once; later calls reuse the same future.
  Future<void> ensureReady() {
    if (state.ready) return Future.value();
    final source = _source;
    if (source == null) return Future.value();
    return _initialization ??= _initialize();
  }

  Future<void> initialize() => ensureReady();

  /// Called when a book opens: waits for startup initialization, then refreshes
  /// (including re-resolving which monitor the window is on).
  Future<void> prepareForReader() async {
    if (!state.ready) {
      await ensureReady();
      return;
    }
    await refreshIfReady();
  }

  /// Refreshes from the platform if initialization already completed. A query
  /// failure keeps the last known calibration.
  Future<void> refreshIfReady() async {
    final source = _source;
    if (!state.ready || source == null) return;
    final MonitorMetrics? metrics;
    try {
      metrics = await source.current().timeout(_queryTimeout);
    } catch (_) {
      return;
    }
    if (metrics == null) return;
    if (!mounted) return;
    state = _stateFor(metrics);
  }

  /// Saves [multiplier] for the current monitor.
  ///
  /// Returns false without changing the state when the value is invalid, the
  /// previously saved overrides could not be read, or the write failed.
  Future<bool> saveManualMultiplier(double multiplier) async {
    if (!multiplier.isFinite || multiplier <= 0) return false;
    return _serializeWrite(() async {
      if (!await _ensureOverridesLoaded()) return false;
      final id = state.monitorId ?? 'default';
      final next = {..._overrides, id: multiplier};
      if (!await _persistOverrides(next)) return false;
      _overrides = next;
      _syncCurrentMonitor(id, multiplier: multiplier, manualOverride: true);
      return true;
    });
  }

  /// Removes the current monitor's manual multiplier.
  ///
  /// Returns false without changing the state when the previously saved
  /// overrides could not be read or the write failed.
  Future<bool> clearManualMultiplier() async {
    return _serializeWrite(() async {
      if (!await _ensureOverridesLoaded()) return false;
      final id = state.monitorId ?? 'default';
      final next = {..._overrides}..remove(id);
      if (!await _persistOverrides(next)) return false;
      _overrides = next;
      _syncCurrentMonitor(id, multiplier: 1.0, manualOverride: false);
      return true;
    });
  }

  /// Applies a committed write to [writtenMonitorId], unless the window moved
  /// to another monitor while the write was in flight. In that case the new
  /// monitor keeps its own auto/override state; reading the freshly committed
  /// map catches an override that was already saved for it.
  void _syncCurrentMonitor(
    String writtenMonitorId, {
    required double multiplier,
    required bool manualOverride,
  }) {
    if (!mounted) return;
    final currentId = state.monitorId ?? 'default';
    if (currentId == writtenMonitorId) {
      state = state.copyWith(
        multiplier: multiplier,
        manualOverride: manualOverride,
      );
      return;
    }
    state = state.copyWith(
      multiplier: _overrides[currentId] ?? 1.0,
      manualOverride: _overrides.containsKey(currentId),
    );
  }

  Future<void> _initialize() async {
    await _loadOverrides();
    MonitorMetrics? metrics;
    try {
      metrics = await _source!.current().timeout(_queryTimeout);
    } catch (_) {
      metrics = null;
    }
    if (!mounted) return;
    state = _stateFor(metrics);
  }

  Future<void> _loadOverrides() async {
    final store = _store;
    if (store == null) {
      _overrides = const {};
      _overridesReadable = true;
      return;
    }
    try {
      _overrides = await store.loadOverrides();
      _overridesReadable = true;
    } catch (_) {
      // Keep the failure sticky: a later manual save/clear must not rewrite the
      // document from an empty map and delete other monitors' overrides.
      _overrides = const {};
      _overridesReadable = false;
    }
  }

  /// Returns whether the override map can be trusted as the on-disk document.
  /// A write must never rewrite the stored document before a successful read:
  /// join initialization if it is still in flight, then retry the load once if
  /// the initial read failed. If the document still cannot be read, refuse to
  /// write over data we could not read.
  Future<bool> _ensureOverridesLoaded() async {
    final store = _store;
    if (store == null) return true;
    if (!state.ready) {
      try {
        await ensureReady();
      } catch (_) {
        return false;
      }
    }
    // Never persist from uninitialized state: the stored document has not been
    // read yet, and writing an empty map would delete other monitors' entries.
    if (!state.ready) return false;
    if (_overridesReadable) return true;
    try {
      _overrides = await store.loadOverrides();
      _overridesReadable = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _persistOverrides(Map<String, double> overrides) async {
    final store = _store;
    if (store == null) return true;
    try {
      await store.saveOverrides(overrides);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Runs save/clear one at a time so overlapping writes build on each other's
  /// committed map instead of racing and dropping an entry.
  Future<bool> _serializeWrite(Future<bool> Function() write) {
    final result = _writeQueue.then((_) => write());
    _writeQueue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  DisplayCalibrationState _stateFor(MonitorMetrics? metrics) {
    final id = (metrics?.id.isNotEmpty ?? false) ? metrics!.id : 'default';
    final autoPpi = metrics?.logicalPpi;
    final base = autoPpi ?? kFallbackLogicalPpi;
    return DisplayCalibrationState(
      ready: true,
      autoAvailable: autoPpi != null,
      baseLppi: base,
      multiplier: _overrides[id] ?? 1.0,
      manualOverride: _overrides.containsKey(id),
      monitorId: id,
      monitorLabel: metrics?.label,
    );
  }
}

/// The seam that reports the current display's physical metrics.
final monitorMetricsSourceProvider = Provider<MonitorMetricsSource>(
  (ref) => const PlatformMonitorMetricsSource(),
);

/// Persistent per-monitor manual calibration overrides.
final displayCalibrationStoreProvider = Provider<DisplayCalibrationStore>(
  (ref) =>
      SettingsDisplayCalibrationStore(ref.watch(settingsRepositoryProvider)),
);

/// The app-wide calibration controller.
final displayCalibrationProvider =
    StateNotifierProvider<
      DisplayCalibrationController,
      DisplayCalibrationState
    >(
      (ref) => DisplayCalibrationController(
        source: ref.watch(monitorMetricsSourceProvider),
        store: ref.watch(displayCalibrationStoreProvider),
      ),
    );
