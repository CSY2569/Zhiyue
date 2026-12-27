import 'package:rbwa/core/settings/settings_store.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';

/// One-time migration for builds before the app-skin model: an explicit
/// reading theme used to drive the whole app's brightness, while the
/// `theme` key stayed unset. Preserve the old look by pinning `theme`.
Future<void> migrateLegacyThemeSettings(SettingsRepository repo) async {
  try {
    if (await repo.getSetting('app_skin') != null) return;
    if (await repo.getSetting('theme') != null) return;
    final reading = await repo.getSetting('reading_theme');
    final String? mode = switch (reading) {
      'night' => 'dark',
      'paper' || 'parchment' => 'light',
      _ => null,
    };
    if (mode == null) return;
    await persistSetting(repo, 'theme', mode);
  } catch (_) {
    // Settings unavailable (core not initialised / DB error): the migration
    // is best-effort and must never break theme hydration.
  }
}
