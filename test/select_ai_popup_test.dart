import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/annotation/models/selection.dart';
import 'package:rbwa/features/annotation/providers/select_ai_popup_provider.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/reader/providers/select_ai_popup_settings.dart';
import 'package:rbwa/features/settings/widgets/reader_section.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/src/rust/models/annotation.dart' show NormRect;

import 'helpers/fake_settings.dart';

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

  group('popup timing', () {
    tearDown(() => PlatformHost.install(const _MouseHost()));

    Selection sel() => Selection(
          page: 0, anchorIndex: 0, currentIndex: 3, text: '测试文本',
          lineRects: [NormRect(x: 0.1, y: 0.2, w: 0.3, h: 0.05)],
        );
    const above = Rect.fromLTWH(10, 20, 100, 16);
    const below = Rect.fromLTWH(10, 40, 100, 16);

    Future<ProviderContainer> boot(
      WidgetTester tester, {
      bool enabled = true,
      bool touch = false,
    }) async {
      PlatformHost.install(touch ? const _TouchHost() : const _MouseHost());
      final container = ProviderContainer(overrides: [
        settingsRepositoryProvider.overrideWithValue(
            FakeSettings({if (enabled) 'select_ai_popup': 'true'})),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SizedBox()),
      ));
      // Initialize listeners first: this lazily builds the enabled provider
      // and starts its async hydration; the pump below flushes it, so the
      // setting is settled before the test commits a selection.
      container.read(selectAiPopupProvider);
      await tester.pump(); // hydrate the setting
      return container;
    }

    testWidgets('off by default: no popup after commit', (tester) async {
      final c = await boot(tester, enabled: false);
      c.read(selectionProvider.notifier).commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.read(selectAiPopupProvider).visible, false);
    });

    testWidgets('on: appears after 300ms, not before', (tester) async {
      final c = await boot(tester);
      c.read(selectionProvider.notifier).commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 299));
      expect(c.read(selectAiPopupProvider).visible, false);
      await tester.pump(const Duration(milliseconds: 1));
      final s = c.read(selectAiPopupProvider);
      expect(s.visible, true);
      expect(s.anchor, below);
    });

    testWidgets('drag cancels; re-commit restarts', (tester) async {
      final c = await boot(tester);
      final n = c.read(selectionProvider.notifier);
      n.commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 200));
      n.updateSelection(sel()); // dragging: anchor cleared
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.read(selectAiPopupProvider).visible, false);
      n.commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(selectAiPopupProvider).visible, true);
    });

    testWidgets('clear hides and cancels', (tester) async {
      final c = await boot(tester);
      final n = c.read(selectionProvider.notifier);
      n.commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 300));
      n.clear();
      expect(c.read(selectAiPopupProvider).visible, false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.read(selectAiPopupProvider).visible, false);
    });

    testWidgets('composer open hides the popup', (tester) async {
      final c = await boot(tester);
      final n = c.read(selectionProvider.notifier);
      n.commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 300));
      n.openComposer(Offset.zero);
      expect(c.read(selectAiPopupProvider).visible, false);
    });

    testWidgets('dismiss hides for this selection only', (tester) async {
      final c = await boot(tester);
      final n = c.read(selectionProvider.notifier);
      final s = sel();
      n.commitSelection(s, above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 300));
      c.read(selectAiPopupProvider.notifier).dismiss();
      expect(c.read(selectAiPopupProvider).visible, false);
      n.commitSelection(s, above, belowAnchor: below); // same selection re-committed
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.read(selectAiPopupProvider).visible, false);
      n.clear();
      n.commitSelection(sel(), above, belowAnchor: below); // new selection
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(selectAiPopupProvider).visible, true);
    });

    testWidgets('touch platform never pops', (tester) async {
      final c = await boot(tester, touch: true);
      c.read(selectionProvider.notifier).commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.read(selectAiPopupProvider).visible, false);
    });

    testWidgets('setting flipped off hides immediately', (tester) async {
      final c = await boot(tester);
      c.read(selectionProvider.notifier).commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 300));
      await c.read(selectAiPopupEnabledProvider.notifier).set(false);
      expect(c.read(selectAiPopupProvider).visible, false);
    });

    testWidgets('late initialization replays the committed selection',
        (tester) async {
      // The overlay mounts the popup notifier lazily (first selection
      // commit), so use a fresh container and do NOT read selectAiPopupProvider
      // until after the commit -- boot() would initialize it too early.
      PlatformHost.install(const _MouseHost());
      final container = ProviderContainer(overrides: [
        settingsRepositoryProvider.overrideWithValue(
            FakeSettings({'select_ai_popup': 'true'})),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SizedBox()),
      ));
      // Hydrate the setting only; the popup notifier stays uninitialized.
      container.read(selectAiPopupEnabledProvider);
      await tester.pump(); // hydrate the setting
      container
          .read(selectionProvider.notifier)
          .commitSelection(sel(), above, belowAnchor: below);
      container.read(selectAiPopupProvider); // late init, after the commit
      await tester.pump(const Duration(milliseconds: 300));
      final s = container.read(selectAiPopupProvider);
      expect(s.visible, true);
      expect(s.anchor, below);
    });

    testWidgets('enabling with a committed selection starts the timer',
        (tester) async {
      final c = await boot(tester, enabled: false);
      c.read(selectionProvider.notifier).commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.read(selectAiPopupProvider).visible, false);
      await c.read(selectAiPopupEnabledProvider.notifier).set(true);
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(selectAiPopupProvider).visible, true);
    });

    testWidgets('off then on re-arms for the committed selection',
        (tester) async {
      final c = await boot(tester);
      c.read(selectionProvider.notifier).commitSelection(sel(), above, belowAnchor: below);
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(selectAiPopupProvider).visible, true);
      await c.read(selectAiPopupEnabledProvider.notifier).set(false);
      expect(c.read(selectAiPopupProvider).visible, false);
      await c.read(selectAiPopupEnabledProvider.notifier).set(true);
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(selectAiPopupProvider).visible, true);
    });
  });
}
