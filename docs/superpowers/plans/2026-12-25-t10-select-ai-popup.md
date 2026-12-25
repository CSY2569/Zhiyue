# T10 划词即弹 AI 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 选区确认 300ms 后弹出紧凑「翻译/解释」快捷卡片（默认关、设置可开），一键走现有 AI 路径。

**Architecture:** 独立 KV 开关（不进 AiConfig）+ 选区状态增加末行锚点 + 独立 popup notifier（计时/取消/dismiss）+ 紧凑卡片组件挂在工具条同一 OverlayPortal 内；完整结果由现有结果卡片承接。

**Tech Stack:** Flutter / Riverpod 2.6.1（Notifier + ref.listen）/ flutter_test / 现有 FakeSettings、FakeAiRepo、PlatformHost fake 模式。

**Spec:** `docs/superpowers/specs/2026-12-25-t10-select-ai-popup-design.md`

## Global Constraints

- 开关默认 **false**；KV 键 `select_ai_popup`；立即持久化（loadSetting/persistSetting）。
- 延迟 **300ms**；拖拽/清除/笔记/便签/开关关 → 取消并隐藏；触摸平台（`PlatformHost.current.touch`）恒不触发（ROADMAP Q5）。
- **不改动 AiConfig JSON**；不引入新依赖；只动 main 分支；不改工具条现有行为。
- 门禁：`cargo test` / `flutter analyze` / `flutter test` 零失败（基线 160 / 0 / 330）。
- 测试环境前缀（所有 flutter/cargo 命令）：
  `export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup CARGO_HOME="$PWD/build/cargo-home" PATH="$PWD/build/flutter-sdk/bin:$PATH"`
- 每个 Task 独立提交；提交信息写「为什么」。

## File Structure

| 文件 | 职责 |
|---|---|
| Create `lib/features/reader/providers/select_ai_popup_settings.dart` | KV 开关 notifier（同构 outline_settings.dart） |
| Modify `lib/features/settings/widgets/reader_section.dart` | 「阅读器」分区加开关行 |
| Modify `lib/features/annotation/providers/selection_provider.dart` | SelectionUiState.aiPopupAnchor + commitSelection belowAnchor |
| Modify `lib/features/annotation/widgets/selection_layer.dart:344,513` | 两处确认调用传末行全局矩形 |
| Create `lib/features/annotation/providers/select_ai_popup_provider.dart` | 弹出时机状态机（计时/取消/dismiss/触摸守卫） |
| Create `lib/features/annotation/widgets/selection_ai_popup.dart` | 紧凑卡片 + 定位 delegate |
| Modify `lib/features/reader/reader_page.dart:512-516` | 工具条 OverlayPortal 内 Stack 追加卡片 |
| Create `test/select_ai_popup_test.dart` | 全部测试（逐 Task 累积） |
| Modify `docs/ROADMAP.md` | T10 状态 → 完成 |

---

### Task 1: 设置开关（provider + 设置行）

**Files:**
- Create: `lib/features/reader/providers/select_ai_popup_settings.dart`
- Modify: `lib/features/settings/widgets/reader_section.dart`
- Test: `test/select_ai_popup_test.dart`（新建）

**Interfaces:**
- Consumes: `settingsRepositoryProvider`、`loadSetting/persistSetting`（core/settings/settings_store.dart）、`SettingsSwitchRow`、`SettingsDraft()`（无参构造）
- Produces: `selectAiPopupEnabledProvider`（`NotifierProvider<SelectAiPopupEnabled, bool>`），`SelectAiPopupEnabled.set(bool)`

- [ ] **Step 1: 写失败测试** — 创建 `test/select_ai_popup_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/reader/providers/select_ai_popup_settings.dart';
import 'package:rbwa/features/settings/widgets/reader_section.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';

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
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test --no-pub test/select_ai_popup_test.dart`（带环境前缀）
Expected: 编译失败（select_ai_popup_settings.dart 不存在）。

- [ ] **Step 3: 实现 provider** — 创建 `lib/features/reader/providers/select_ai_popup_settings.dart`：

```dart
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
```

- [ ] **Step 4: 设置行** — `reader_section.dart`：顶部加 import
`import 'package:rbwa/features/reader/providers/select_ai_popup_settings.dart';`
在「目录默认全展开」SettingsSwitchRow 之后插入：

```dart
        SettingsSwitchRow(
          title: '划词即弹 AI',
          description: '选中文字后短暂延迟弹出翻译/解释快捷卡片；关闭则仅显示标记工具条',
          value: ref.watch(selectAiPopupEnabledProvider),
          onChanged: (v) =>
              ref.read(selectAiPopupEnabledProvider.notifier).set(v),
        ),
```

- [ ] **Step 5: 跑测试确认通过**

Run: `flutter test --no-pub test/select_ai_popup_test.dart`
Expected: 3 个测试全过。

- [ ] **Step 6: 提交**

```bash
git add lib/features/reader/providers/select_ai_popup_settings.dart lib/features/settings/widgets/reader_section.dart test/select_ai_popup_test.dart
git commit -m "feat(settings): opt-in toggle for the select-to-AI popup (T10)

Reading interaction preference, persisted immediately in the settings KV
(select_ai_popup, default off) -- kept out of AiConfig so the service
config JSON stays untouched."
```

---

### Task 2: 选区末行锚点

**Files:**
- Modify: `lib/features/annotation/providers/selection_provider.dart:11-78`
- Modify: `lib/features/annotation/widgets/selection_layer.dart:344-352,513-521`
- Test: `test/select_ai_popup_test.dart`（追加）

**Interfaces:**
- Consumes: `Selection.lineRects`（`List<NormRect>`，归一化）、图层 `render.localToGlobal`
- Produces: `SelectionUiState.aiPopupAnchor`（`Rect?`）；`commitSelection(Selection sel, Rect anchor, {Rect? belowAnchor})`；copyWith 的 `aiPopupAnchor` / `clearAiPopupAnchor`

- [ ] **Step 1: 写失败测试** — 在 `test/select_ai_popup_test.dart` 的 `main()` 内追加（并补 import）：

```dart
// 追加 import：
// import 'package:rbwa/features/annotation/models/selection.dart';
// import 'package:rbwa/features/annotation/providers/selection_provider.dart';
// import 'package:rbwa/src/rust/models/annotation.dart' show NormRect;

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
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test --no-pub test/select_ai_popup_test.dart`
Expected: 编译失败（belowAnchor 参数不存在）。

- [ ] **Step 3: 扩展状态** — `selection_provider.dart`：

`SelectionUiState` 构造加 `this.aiPopupAnchor,`；字段区（composerPos 后）加：

```dart
  /// Global rect of the selection's LAST line; the select-to-AI popup
  /// anchors below it (T10). Null while dragging / when no selection.
  final Rect? aiPopupAnchor;
```

`copyWith` 签名加 `Rect? aiPopupAnchor, bool clearAiPopupAnchor = false,`；
返回式加 `aiPopupAnchor: clearAiPopupAnchor ? null : (aiPopupAnchor ?? this.aiPopupAnchor),`。

`updateSelection` 的 copyWith 加 `clearAiPopupAnchor: true,`。
`commitSelection` 改为：

```dart
  /// Drag finished: anchor the toolbar above the selection (FEATURES 4.2.1)
  /// and the select-to-AI popup below its last line (T10).
  void commitSelection(Selection sel, Rect anchor, {Rect? belowAnchor}) {
    state = state.copyWith(
      selection: sel,
      toolbarAnchor: anchor,
      aiPopupAnchor: belowAnchor,
      clearAiPopupAnchor: belowAnchor == null,
    );
  }
```

- [ ] **Step 4: 两处调用点传末行矩形** — `selection_layer.dart` 两处（:344 与 :513）同改：
在 `final first = sel.lineRects.first;` 后加 `final last = sel.lineRects.last;`，
commitSelection 调用追加第三参数：

```dart
    ref.read(selectionProvider.notifier).commitSelection(
          sel,
          Rect.fromLTWH(
            origin.dx + first.x * size.width,
            origin.dy + first.y * size.height,
            first.w * size.width,
            first.h * size.height,
          ),
          belowAnchor: Rect.fromLTWH(
            origin.dx + last.x * size.width,
            origin.dy + last.y * size.height,
            last.w * size.width,
            last.h * size.height,
          ),
        );
```

- [ ] **Step 5: 跑测试确认通过**

Run: `flutter test --no-pub test/select_ai_popup_test.dart test/selection_layer_test.dart`
Expected: 全过（含既有选区测试无回归）。

- [ ] **Step 6: 提交**

```bash
git add lib/features/annotation/providers/selection_provider.dart lib/features/annotation/widgets/selection_layer.dart test/select_ai_popup_test.dart
git commit -m "feat(selection): carry the last-line global rect for the AI popup

The popup (T10) anchors below the selection while the toolbar stays above
the first line; both rects come from the same commit-time geometry so they
can never drift apart."
```

---

### Task 3: 弹出时机状态机

**Files:**
- Create: `lib/features/annotation/providers/select_ai_popup_provider.dart`
- Test: `test/select_ai_popup_test.dart`（追加）

**Interfaces:**
- Consumes: `selectionProvider`（SelectionUiState）、`selectAiPopupEnabledProvider`、`PlatformHost.current.touch`
- Produces: `selectAiPopupProvider`（`NotifierProvider<SelectAiPopup, SelectAiPopupState>`）；`SelectAiPopupState({bool visible, Rect? anchor})`；`SelectAiPopup.dismiss()`

- [ ] **Step 1: 写失败测试** — 追加（补 import：`dart:async` 不需要；加
`import 'package:rbwa/features/annotation/providers/select_ai_popup_provider.dart';`
`import 'package:rbwa/platform/platform_host.dart';`）：

```dart
// 文件顶部（main 外）加宿主 fake（与 platform_host_test.dart 同模式）：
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

// main() 内追加 group：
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
      await tester.pump(); // 开关水合
      container.read(selectAiPopupProvider); // 初始化监听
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
      n.updateSelection(sel()); // 拖拽中：anchor 清空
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
      n.commitSelection(s, above, belowAnchor: below); // 同一选区重确认
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.read(selectAiPopupProvider).visible, false);
      n.clear();
      n.commitSelection(sel(), above, belowAnchor: below); // 新选区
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
  });
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test --no-pub test/select_ai_popup_test.dart`
Expected: 编译失败（select_ai_popup_provider.dart 不存在）。

- [ ] **Step 3: 实现状态机** — 创建 `lib/features/annotation/providers/select_ai_popup_provider.dart`：

```dart
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/reader/providers/select_ai_popup_settings.dart';
import 'package:rbwa/platform/platform_host.dart';

/// Visibility + anchor of the select-to-AI quick card (ROADMAP T10).
class SelectAiPopupState {
  const SelectAiPopupState({this.visible = false, this.anchor});
  final bool visible;
  final Rect? anchor;
}

/// Shows the quick card 300ms after a selection commits. Any drag, clear,
/// note/composer open or setting flip cancels/hides it. Touch platforms are
/// excluded this round (ROADMAP Q5: their selection UX differs).
class SelectAiPopup extends Notifier<SelectAiPopupState> {
  static const _delay = Duration(milliseconds: 300);
  Timer? _timer;
  Selection? _lastSel;
  Selection? _dismissedFor;

  @override
  SelectAiPopupState build() {
    ref.onDispose(() => _timer?.cancel());
    ref.listen(selectionProvider, (prev, next) => _sync(next));
    ref.listen(selectAiPopupEnabledProvider, (prev, next) {
      if (!next) _hide();
    });
    return const SelectAiPopupState();
  }

  void _sync(SelectionUiState s) {
    final committed = s.selection != null &&
        s.toolbarAnchor != null &&
        s.aiPopupAnchor != null &&
        s.noteTargetId == null &&
        s.composerPos == null;
    if (!committed ||
        !ref.read(selectAiPopupEnabledProvider) ||
        PlatformHost.current.touch) {
      _timer?.cancel();
      _timer = null;
      _lastSel = null;
      if (s.selection == null) _dismissedFor = null;
      if (state.visible) state = const SelectAiPopupState();
      return;
    }
    if (identical(_dismissedFor, s.selection)) return;
    if (identical(_lastSel, s.selection)) {
      // Same selection re-committed (layout change): refresh the anchor only.
      if (state.visible) {
        state = SelectAiPopupState(visible: true, anchor: s.aiPopupAnchor);
      }
      return;
    }
    _lastSel = s.selection;
    _timer?.cancel();
    final anchor = s.aiPopupAnchor;
    _timer = Timer(_delay, () {
      _timer = null;
      state = SelectAiPopupState(visible: true, anchor: anchor);
    });
  }

  /// Hide for the current selection's lifetime (the card's × button); a
  /// cleared or new selection resets it.
  void dismiss() {
    _dismissedFor = ref.read(selectionProvider).selection;
    _hide();
  }

  void _hide() {
    _timer?.cancel();
    _timer = null;
    if (state.visible) state = const SelectAiPopupState();
  }
}

/// Riverpod provider for the select-to-AI popup state.
final selectAiPopupProvider =
    NotifierProvider<SelectAiPopup, SelectAiPopupState>(SelectAiPopup.new);
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test --no-pub test/select_ai_popup_test.dart`
Expected: 全部通过（Task 1/2 的 5 个 + 本组 8 个）。

- [ ] **Step 5: 提交**

```bash
git add lib/features/annotation/providers/select_ai_popup_provider.dart test/select_ai_popup_test.dart
git commit -m "feat(annotation): popup timing state machine for select-to-AI

300ms after a selection commits; drags/clears/notes/composer/setting-off
cancel it, dismiss() suppresses only the current selection, touch hosts
never pop (Q5). Kept separate from SelectionNotifier so the toolbar state
stays untouched."
```

---

### Task 4: 紧凑卡片组件 + 挂载

**Files:**
- Create: `lib/features/annotation/widgets/selection_ai_popup.dart`
- Modify: `lib/features/reader/reader_page.dart:512-516`（工具条 OverlayPortal）
- Test: `test/select_ai_popup_test.dart`（追加）

**Interfaces:**
- Consumes: `selectAiPopupProvider`、`selectionProvider`、`aiProvider.notifier.startAction(AiActionType, String, {required int? bookId, required String? bookTitle})`（不读选区，text 已传参 → 可先清选区）
- Produces: `SelectionAiPopup({int? bookId, String? bookTitle})`（ConsumerWidget）

- [ ] **Step 1: 写失败测试** — 追加 import：
`import 'package:rbwa/features/ai/providers/ai_provider.dart';`
`import 'package:rbwa/features/annotation/widgets/selection_ai_popup.dart';`
`import 'package:rbwa/src/rust/models/ai.dart' show AiActionType;`
`import 'helpers/fake_ai_repo.dart';`
`import 'package:rbwa/data/repositories/ai_repository.dart';`
并在 main() 追加：

```dart
  group('popup card', () {
    tearDown(() => PlatformHost.install(const _MouseHost()));

    Selection sel() => Selection(
          page: 0, anchorIndex: 0, currentIndex: 3, text: '测试文本',
          lineRects: [NormRect(x: 0.1, y: 0.2, w: 0.3, h: 0.05)],
        );

    Future<(ProviderContainer, FakeAiRepo)> boot(WidgetTester tester) async {
      PlatformHost.install(const _MouseHost());
      final repo = FakeAiRepo();
      final container = ProviderContainer(overrides: [
        settingsRepositoryProvider
            .overrideWithValue(FakeSettings({'select_ai_popup': 'true'})),
        aiRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SelectionAiPopup(bookId: 1, bookTitle: '测试书'),
          ),
        ),
      ));
      await tester.pump();
      container.read(selectAiPopupProvider);
      return (container, repo);
    }

    testWidgets('renders translate/explain after the delay', (tester) async {
      final (c, _) = await boot(tester);
      c.read(selectionProvider.notifier).commitSelection(
          sel(), const Rect.fromLTWH(100, 100, 200, 16),
          belowAnchor: const Rect.fromLTWH(100, 120, 200, 16));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('翻译'), findsOneWidget);
      expect(find.text('解释'), findsOneWidget);
    });

    testWidgets('translate fires the action and dismisses', (tester) async {
      final (c, repo) = await boot(tester);
      c.read(selectionProvider.notifier).commitSelection(
          sel(), const Rect.fromLTWH(100, 100, 200, 16),
          belowAnchor: const Rect.fromLTWH(100, 120, 200, 16));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('翻译'));
      await tester.pumpAndSettle();
      expect(c.read(selectionProvider).selection, isNull);
      expect(find.text('翻译'), findsNothing);
      final msgs = repo.savedMessages.values.first;
      expect(msgs.first.actionType, AiActionType.translate);
      expect(msgs.first.content, '测试文本');
    });

    testWidgets('close hides but keeps the selection', (tester) async {
      final (c, _) = await boot(tester);
      c.read(selectionProvider.notifier).commitSelection(
          sel(), const Rect.fromLTWH(100, 100, 200, 16),
          belowAnchor: const Rect.fromLTWH(100, 120, 200, 16));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byTooltip('关闭'));
      await tester.pump();
      expect(find.text('翻译'), findsNothing);
      expect(c.read(selectionProvider).selection, isNotNull);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('翻译'), findsNothing);
    });

    testWidgets('flips above when below does not fit', (tester) async {
      final (c, _) = await boot(tester);
      // 测试视口 800x600：锚点贴底，下方放不下 → 翻到上方。
      c.read(selectionProvider.notifier).commitSelection(
          sel(), const Rect.fromLTWH(300, 540, 200, 16),
          belowAnchor: const Rect.fromLTWH(300, 560, 200, 16));
      await tester.pump(const Duration(milliseconds: 300));
      final card = find.descendant(
          of: find.byType(SelectionAiPopup), matching: find.byType(Material));
      expect(tester.getTopLeft(card).dy, lessThan(560));
    });
  });
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test --no-pub test/select_ai_popup_test.dart`
Expected: 编译失败（selection_ai_popup.dart 不存在）。

- [ ] **Step 3: 实现卡片** — 创建 `lib/features/annotation/widgets/selection_ai_popup.dart`：

```dart
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/annotation/providers/select_ai_popup_provider.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/src/rust/models/ai.dart' show AiActionType;

/// Compact translate/explain card shown shortly after a selection commits
/// (ROADMAP T10, opt-in via 设置 → 阅读器). Mounts beside the mark toolbar
/// in the same overlay portal; the full answer is handled by the existing
/// AI result card, so this widget only triggers the action.
class SelectionAiPopup extends ConsumerWidget {
  const SelectionAiPopup({super.key, this.bookId, this.bookTitle});

  final int? bookId;
  final String? bookTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final popup = ref.watch(selectAiPopupProvider);
    final anchor = popup.anchor;
    if (!popup.visible || anchor == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final screen = Size(constraints.maxWidth, constraints.maxHeight);
      final card = Material(
        color: theme.colorScheme.surfaceContainerHigh,
        elevation: 4,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PopupButton(
                icon: LucideIcons.languages,
                label: '翻译',
                onTap: () => _aiAction(ref, AiActionType.translate),
              ),
              _PopupButton(
                icon: LucideIcons.lightbulb,
                label: '解释',
                onTap: () => _aiAction(ref, AiActionType.explain),
              ),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 16),
                tooltip: '关闭',
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    ref.read(selectAiPopupProvider.notifier).dismiss(),
              ),
            ],
          ),
        ),
      );
      return CustomSingleChildLayout(
        delegate: _PopupLayout(anchor: anchor, screen: screen),
        child: IntrinsicWidth(child: card),
      );
    });
  }

  /// Same path as the toolbar's AI buttons, but clears the selection FIRST
  /// so the popup and toolbar dismiss immediately; startAction already holds
  /// the text and never reads the selection provider.
  void _aiAction(WidgetRef ref, AiActionType action) {
    final sel = ref.read(selectionProvider).selection;
    if (sel == null) return;
    ref.read(selectionProvider.notifier).clear();
    unawaited(ref.read(aiProvider.notifier).startAction(
          action,
          sel.text,
          bookId: bookId,
          bookTitle: bookTitle,
        ));
  }
}

class _PopupButton extends StatelessWidget {
  const _PopupButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }
}

/// Below the selection's last line, clamped into the viewport; flips above
/// when there is no room below (the toolbar owns the space above, so the
/// flip only happens at the very bottom edge).
class _PopupLayout extends SingleChildLayoutDelegate {
  _PopupLayout({required this.anchor, required this.screen});

  final Rect anchor;
  final Size screen;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const gap = 8.0;
    const margin = 12.0;
    var dx = anchor.center.dx - childSize.width / 2;
    dx = dx.clamp(margin, math.max(margin, screen.width - childSize.width - margin));
    var dy = anchor.bottom + gap;
    if (dy + childSize.height > screen.height - margin) {
      dy = anchor.top - gap - childSize.height;
    }
    dy = dy.clamp(margin, math.max(margin, screen.height - childSize.height - margin));
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(_PopupLayout old) =>
      old.anchor != anchor || old.screen != screen;
}
```

- [ ] **Step 4: 挂载** — `reader_page.dart`：加 import
`import 'package:rbwa/features/annotation/widgets/selection_ai_popup.dart';`
把工具条 OverlayPortal（:512-516）改为：

```dart
              OverlayPortal(
                controller: _toolbarController,
                overlayChildBuilder: (_) => Stack(
                  children: [
                    FloatingToolbar(bookId: book?.id, bookTitle: book?.title),
                    SelectionAiPopup(bookId: book?.id, bookTitle: book?.title),
                  ],
                ),
              ),
```

- [ ] **Step 5: 跑测试确认通过**

Run: `flutter test --no-pub test/select_ai_popup_test.dart`
Expected: 全部通过（17 个）。

- [ ] **Step 6: 提交**

```bash
git add lib/features/annotation/widgets/selection_ai_popup.dart lib/features/reader/reader_page.dart test/select_ai_popup_test.dart
git commit -m "feat(reader): select-to-AI quick card (ROADMAP T10)

Opt-in compact translate/explain card below the selection, 300ms after
commit; reuses startAction and the existing result card, dismisses on
action so the answer surface takes over immediately. Saves one click on
the highest-frequency AI entry point without disturbing the mark toolbar."
```

---

### Task 5: 全量门禁 + 回归 + ROADMAP 状态

**Files:**
- Modify: `docs/ROADMAP.md`（§2 总表 T10 行 + §3 T10 标题）
- Test: 全量

**Interfaces:**
- Consumes: 前四个 Task 的全部产物
- Produces: 门禁证据 + 手动验收清单交付

- [ ] **Step 1: 全量门禁**

Run（环境前缀）:
```bash
cargo test --manifest-path rust/Cargo.toml --locked 2>&1 | grep 'test result'
flutter analyze --no-pub
flutter test --no-pub
```
Expected: cargo 158+2 全过；analyze 零问题；flutter ≥347 全过（330 基线 + 17 新增）。

- [ ] **Step 2: ai_config 原样读回回归**

Run: `flutter test --no-pub test/ai_ui_test.dart`
Expected: 全过（含设置保存/读回用例；本功能未触碰 AiConfig，KV 独立键）。

- [ ] **Step 3: 更新 ROADMAP 状态** — §2 总表 T10 行改为：
`| T10 | 划词即弹 AI 快捷操作 | ~~P2~~ **完成** | S | ✅ 2026-12-25（默认关，设置可开；触摸端待 Android 轮） |`
§3 标题改为：`### T10 · 划词即弹 AI（P2 · S）—— **✅ 已完成 2026-12-25**`

- [ ] **Step 4: 交付手动验收清单** — 按 spec §6 清单在会话中交付给用户实机勾选。

- [ ] **Step 5: 提交**

```bash
git add docs/ROADMAP.md
git commit -m "docs(roadmap): mark T10 select-to-AI popup complete

Gates green (cargo 160 / analyze 0 / flutter 347); ai_config read-back
regression passed; manual acceptance checklist delivered."
```