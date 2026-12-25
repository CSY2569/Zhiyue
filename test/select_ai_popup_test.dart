import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/annotation/models/selection.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/reader/providers/select_ai_popup_settings.dart';
import 'package:rbwa/features/settings/widgets/reader_section.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/src/rust/models/annotation.dart' show NormRect;

import 'helpers/fake_settings.dart';

void main() {
  test('popup setting defaults off, hydrates true from KV', () async {
    final settings = FakeSettings({'select_ai_popup': 'true'});
    final container = ProviderContainer(overrides: [
      settingsRepositoryProvider.overrideWithValue(settings),
    ]);
    addTearDown(container.dispose);
    expect(container.read(selectAiPopupEnabledProvider), false);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(selectAiPopupEnabledProvider), true);
  });

  test('set persists immediately', () async {
    final settings = FakeSettings();
    final container = ProviderContainer(overrides: [
      settingsRepositoryProvider.overrideWithValue(settings),
    ]);
    addTearDown(container.dispose);
    await container.read(selectAiPopupEnabledProvider.notifier).set(true);
    expect(container.read(selectAiPopupEnabledProvider), true);
    expect(settings.writes['select_ai_popup'], 'true');
  });

  testWidgets('reader section shows the toggle and flips persist',
      (tester) async {
    final settings = FakeSettings();
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsRepositoryProvider.overrideWithValue(settings)],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ReaderSection(draft: SettingsDraft())),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('划词即弹 AI'), findsOneWidget);
    final tile = find.widgetWithText(SwitchListTile, '划词即弹 AI');
    await tester.tap(find.descendant(of: tile, matching: find.byType(Switch)));
    await tester.pump();
    expect(settings.writes['select_ai_popup'], 'true');
  });

  test('commitSelection stores the below-anchor; clear removes it', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final sel = Selection(
      page: 0,
      anchorIndex: 0,
      currentIndex: 3,
      text: '测试文本',
      lineRects: [NormRect(x: 0.1, y: 0.2, w: 0.3, h: 0.05)],
    );
    const above = Rect.fromLTWH(10, 20, 100, 16);
    const below = Rect.fromLTWH(10, 40, 100, 16);
    container
        .read(selectionProvider.notifier)
        .commitSelection(sel, above, belowAnchor: below);
    expect(container.read(selectionProvider).aiPopupAnchor, below);
    expect(container.read(selectionProvider).toolbarAnchor, above);
    container.read(selectionProvider.notifier).clear();
    expect(container.read(selectionProvider).aiPopupAnchor, isNull);
  });

  test('updateSelection (drag) clears the below-anchor', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final sel = Selection(
      page: 0, anchorIndex: 0, currentIndex: 1, text: 'a',
      lineRects: [NormRect(x: 0, y: 0, w: 0.1, h: 0.05)],
    );
    container.read(selectionProvider.notifier).commitSelection(
        sel, Rect.zero, belowAnchor: const Rect.fromLTWH(0, 20, 10, 16));
    container.read(selectionProvider.notifier).updateSelection(sel);
    expect(container.read(selectionProvider).aiPopupAnchor, isNull);
  });
}
