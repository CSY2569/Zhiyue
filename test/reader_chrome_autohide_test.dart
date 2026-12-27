import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/data/repositories/translation_repository.dart';
import 'package:rbwa/features/reader/providers/reader_chrome_autohide.dart';
import 'package:rbwa/features/settings/settings_page.dart';
import 'package:rbwa/platform/platform_host.dart';

import 'helpers/fake_ai_repo.dart';
import 'helpers/fake_settings.dart';
import 'helpers/fake_translation_repo.dart';

class _TouchHost extends PlatformHost {
  const _TouchHost();

  @override
  bool get touch => true;
}

class _MouseHost extends PlatformHost {
  const _MouseHost();

  @override
  bool get touch => false;
}

Widget _settingsApp() => ProviderScope(
      overrides: [
        aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
        translationRepositoryProvider.overrideWithValue(FakeTranslationRepo()),
        settingsRepositoryProvider.overrideWithValue(FakeSettings()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const SettingsPage(),
      ),
    );

void main() {
  tearDown(() => PlatformHost.install(const _MouseHost()));

  test('defaults to true, persists, and hydrates a stored false', () async {
    final settings = FakeSettings();
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(settings)],
    );
    addTearDown(container.dispose);
    expect(container.read(readerChromeAutohideProvider), isTrue);
    await container.read(readerChromeAutohideProvider.notifier).set(false);
    expect(settings.writes['reader_chrome_autohide'], 'false');
    expect(container.read(readerChromeAutohideProvider), isFalse);

    final seeded = FakeSettings({'reader_chrome_autohide': 'false'});
    final seededContainer = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(seeded)],
    );
    addTearDown(seededContainer.dispose);
    seededContainer.read(readerChromeAutohideProvider);
    await pumpEventQueue();
    expect(seededContainer.read(readerChromeAutohideProvider), isFalse);

    final invalid = FakeSettings({'reader_chrome_autohide': 'nope'});
    final invalidContainer = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(invalid)],
    );
    addTearDown(invalidContainer.dispose);
    invalidContainer.read(readerChromeAutohideProvider);
    await pumpEventQueue();
    expect(invalidContainer.read(readerChromeAutohideProvider), isTrue);
  });

  testWidgets('auto-hide switch is visible only on a tablet', (tester) async {
    PlatformHost.install(const _TouchHost());
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_settingsApp());
    await tester.pumpAndSettle();
    expect(find.text('自动隐藏阅读工具栏'), findsOneWidget);

    tester.view.physicalSize = const Size(640, 3000);
    await tester.pumpAndSettle();
    expect(find.text('自动隐藏阅读工具栏'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
