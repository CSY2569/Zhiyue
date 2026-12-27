import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/settings/settings_store.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';

/// App-skin preference (P1): editorial / graphite / warm.
///
/// Persisted to the `settings` KV table via [SettingsRepository]
/// (`app_skin` key), mirroring ThemeController: hydrate async and treat
/// persistence failures as non-fatal.
class SkinController extends Notifier<AppSkin> {
  static const _key = 'app_skin';

  @override
  AppSkin build() {
    _hydrate();
    return AppSkin.editorial;
  }

  Future<void> _hydrate() async {
    final value = await loadSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      parseAppSkin,
    );
    if (value != null) state = value;
  }

  Future<void> set(AppSkin skin) async {
    state = skin;
    await persistSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      skin.name,
    );
  }
}

/// Riverpod provider for the active app skin.
final skinControllerProvider =
    NotifierProvider<SkinController, AppSkin>(SkinController.new);
