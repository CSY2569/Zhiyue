import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/settings/settings_store.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';

/// Whether the tablet reader hides its title bar and toolbar after a period
/// of inactivity.
///
/// Persisted to the `settings` KV table (`reader_chrome_autohide` key,
/// `true`/`false`). Missing or malformed values keep the default `true`.
/// Phones and desktop readers ignore the value; the phone keeps its manual
/// center-tap chrome toggle and the desktop never auto-hides.
class ReaderChromeAutohide extends Notifier<bool> {
  static const _key = 'reader_chrome_autohide';

  @override
  bool build() {
    _hydrate();
    return true;
  }

  Future<void> _hydrate() async {
    final value = await loadSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      (raw) => raw == 'true' ? true : (raw == 'false' ? false : null),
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

/// Riverpod provider for the tablet reader's auto-hide preference.
final readerChromeAutohideProvider =
    NotifierProvider<ReaderChromeAutohide, bool>(ReaderChromeAutohide.new);
