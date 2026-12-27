import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/settings/widgets/appearance_section.dart';

import 'helpers/fake_settings.dart';

void main() {
  // The three segmented pickers need room; a phone-width surface would make
  // them wrap or overflow instead of exercising the real layout.
  Future<FakeSettings> pumpAppearanceSection(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = FakeSettings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
        ],
        child: MaterialApp(
          home: Scaffold(body: AppearanceSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return settings;
  }

  testWidgets('appearance section shows skin, brightness and page-palette rows',
      (tester) async {
    await pumpAppearanceSection(tester);

    expect(find.text('纸本编辑'), findsOneWidget);
    expect(find.text('石墨工具'), findsOneWidget);
    expect(find.text('暖纸手账'), findsOneWidget);
    expect(find.text('透蓝'), findsOneWidget);
    expect(find.text('明暗'), findsOneWidget);
    expect(find.text('页面配色'), findsOneWidget);
  });

  testWidgets('selecting a skin persists app_skin immediately', (tester) async {
    final settings = await pumpAppearanceSection(tester);

    await tester.tap(find.text('石墨工具'));
    await tester.pumpAndSettle();

    expect(settings.writes['app_skin'], 'graphite');
  });

  testWidgets('selecting dark persists theme immediately', (tester) async {
    final settings = await pumpAppearanceSection(tester);

    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();

    expect(settings.writes['theme'], 'dark');
  });

  testWidgets('selecting night persists reading_theme immediately',
      (tester) async {
    final settings = await pumpAppearanceSection(tester);

    await tester.tap(find.text('暗夜'));
    await tester.pumpAndSettle();

    expect(settings.writes['reading_theme'], 'night');
  });

  testWidgets('selecting 透蓝 persists app_skin and reveals the glass switch',
      (tester) async {
    final settings = await pumpAppearanceSection(tester);
    expect(find.text('玻璃效果'), findsNothing);
    await tester.tap(find.text('透蓝'));
    await tester.pumpAndSettle();
    expect(settings.writes['app_skin'], 'glass');
    expect(find.text('玻璃效果'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(settings.writes['glass_effects'], 'false');
  });

  testWidgets('four skin choices fit a phone-width layout without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = FakeSettings({'app_skin': 'glass'});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsRepositoryProvider.overrideWithValue(settings)],
        child: MaterialApp(home: Scaffold(body: AppearanceSection())),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['纸本编辑', '石墨工具', '暖纸手账', '透蓝']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('玻璃效果'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
