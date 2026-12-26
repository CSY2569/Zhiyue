import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/settings/settings_store.dart';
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
abstract class DisplayCalibrationStore {
  Future<Map<String, double>> loadOverrides();

  Future<void> saveOverrides(Map<String, double> value);
}

/// Stores manual multipliers in the settings KV table as
/// `{"version":1,"overrides":{"<monitorId>":{"multiplier":<positive>}}}`.
class SettingsDisplayCalibrationStore implements DisplayCalibrationStore {
  SettingsDisplayCalibrationStore(this._settings);

  final SettingsRepository _settings;

  static const _key = 'reader_display_calibration_v1';

  @override
  Future<Map<String, double>> loadOverrides() async {
    final raw = await loadSetting<String>(_settings, _key, (raw) => raw);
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
    await _settings.setSetting(
      _key,
      jsonEncode({
        'version': 1,
        'overrides': {
          for (final entry in overrides.entries)
            entry.key: {'multiplier': entry.value},
        },
      }),
    );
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
    if (decoded['version'] != 1) return const {};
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
    : super(const DisplayCalibrationState());

  /// A controller around a fixed state, for tests and screens that seed the
  /// calibration rather than reading the platform.
  DisplayCalibrationController.seeded(super.state)
    : _source = null,
      _store = null;

  final MonitorMetricsSource? _source;
  final DisplayCalibrationStore? _store;
  Future<void>? _initialization;
  Map<String, double> _overrides = const {};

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

  /// Saves [multiplier] for the current monitor. Non-positive and non-finite
  /// values are ignored.
  Future<void> saveManualMultiplier(double multiplier) async {
    if (!multiplier.isFinite || multiplier <= 0) return;
    final id = state.monitorId ?? 'default';
    _overrides = {..._overrides, id: multiplier};
    await _persist();
    if (!mounted) return;
    state = state.copyWith(multiplier: multiplier, manualOverride: true);
  }

  /// Removes the current monitor's manual multiplier.
  Future<void> clearManualMultiplier() async {
    final id = state.monitorId ?? 'default';
    _overrides = {..._overrides}..remove(id);
    await _persist();
    if (!mounted) return;
    state = state.copyWith(multiplier: 1.0, manualOverride: false);
  }

  Future<void> _initialize() async {
    try {
      _overrides = await _store?.loadOverrides() ?? const {};
    } catch (_) {
      _overrides = const {};
    }
    MonitorMetrics? metrics;
    try {
      metrics = await _source!.current().timeout(_queryTimeout);
    } catch (_) {
      metrics = null;
    }
    if (!mounted) return;
    state = _stateFor(metrics);
  }

  Future<void> _persist() async {
    try {
      await _store?.saveOverrides(_overrides);
    } catch (_) {
      // The in-memory calibration still applies.
    }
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
