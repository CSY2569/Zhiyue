import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/settings/settings_store.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';

/// Whether a committed text selection pops the compact translate/explain
/// card after a short delay (设置 → 阅读器, ROADMAP T10).
///
/// Persisted to the `settings` KV table (`select_ai_popup` key), mirroring
/// OutlineExpandAll. Off by default: the popup is an opt-in accelerator,
/// never an interruption of the existing mark-toolbar flow. Deliberately
/// NOT part of AiConfig -- it is a reading interaction, not an AI service
/// setting, and the ai_config JSON must stay untouched.
class SelectAiPopupEnabled extends Notifier<bool> {
  static const _key = 'select_ai_popup';

  @override
  bool build() {
    _hydrate();
    return false;
  }

  Future<void> _hydrate() async {
    final value = await loadSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      (raw) => raw == 'true',
    );
    if (value != null) state = value;
  }

  Future<void> set(bool value) async {
    state = value;
    await persistSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      value ? 'true' : 'false',
    );
  }
}

/// Riverpod provider for the select-to-AI popup preference.
final selectAiPopupEnabledProvider =
    NotifierProvider<SelectAiPopupEnabled, bool>(SelectAiPopupEnabled.new);
