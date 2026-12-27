import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/settings/settings_store.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';

/// Whether the glass skin draws live background blur / translucency.
///
/// Persisted to the `settings` KV table (`glass_effects` key, `true`/`false`).
/// Missing or malformed values keep the default `true`. Other skins ignore it.
class GlassEffectsController extends Notifier<bool> {
  static const _key = 'glass_effects';

  @override
  bool build() {
    _hydrate();
    return true;
  }

  Future<void> _hydrate() async {
    final value = await loadSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      _parse,
    );
    if (value != null) state = value;
  }

  bool? _parse(String raw) => raw == 'true' ? true : (raw == 'false' ? false : null);

  Future<void> set(bool enabled) async {
    state = enabled;
    await persistSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      enabled ? 'true' : 'false',
    );
  }
}

/// Riverpod provider for the glass-effects preference.
final glassEffectsProvider =
    NotifierProvider<GlassEffectsController, bool>(GlassEffectsController.new);
