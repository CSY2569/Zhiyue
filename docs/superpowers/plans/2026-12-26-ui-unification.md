# 统一界面骨架与雾蓝强调色 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 按 `docs/superpowers/specs/2026-12-26-ui-unification-design.md` 统一首页、二级页、三级浮层的骨架与组件语言，并把 A 纸本编辑 / B 石墨工具的强调色改为雾蓝 Mist（C 暖纸手账保留暖色与全部色板）。

**Architecture:** 主题层先固定统一几何、阴影、交互色与输入/按钮/分段组件；再新增共享 `NavPillButton` / `PageHeader` / `AppPanel`；随后按「共享控件 → 二级页与窗口栏 → 书库骨架 → 书库组件与旧结构变体清理 → 其余表面清理 → 文档截图」推进。书库从 `FloatingPanels` 双面板改为停靠式分类栏 + 内容区；分类栏底部固定设置/明暗；首页标题行是 4 个同规格按钮；导入固定在右下角；窄窗用窗口栏菜单打开抽屉。

**Tech Stack:** Flutter（Material 3）/ Riverpod 2.6.1 / GoRouter / flutter_test；Rust 不改。

**Spec:** `docs/superpowers/specs/2026-12-26-ui-unification-design.md`

## Global Constraints

- 工作目录 `/Data/Zhiyue`，分支 `main`，允许直接提交；每任务独立提交，提交信息写「为什么」。
- 测试/构建前统一前缀：
  `export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup CARGO_HOME="$PWD/build/cargo-home" PATH="$PWD/build/flutter-sdk/bin:$PATH"`
- 门禁：`flutter analyze --no-pub` 零问题；`flutter test --no-pub` 全通过（计划开始时 497 通过）。不新增依赖，不改 Rust，不跑 cargo。
- 若构建/测试把 `pubspec.lock` 改成镜像写入，提交前必须 `git checkout -- pubspec.lock`；`git status --short` 必须只剩本任务预期文件。
- 截图永不提交；`build/screenshots/`、`.superpowers/` 都是本地路径。
- A/B 强调色 token 逐值固定：浅色 `#3F6E9E / #FFFFFF / #E5EFF8 / #2B4A66`；深色 `#8FB6DF / #14212E / #223549 / #DCEAF7`。C 暖纸手账现有色板与暖色强调完全不动。
- 统一几何：`radiusSmall 6`、`radiusMedium 10`、`radiusPanel 16`、`cardRadius 12`；面板阴影 `0 12 30`（深色 `0 14 36`）、卡片 `0 6 16`、封面 `0 4 10`（数值为 `offset.dy / blurRadius`）。主操作按钮均为药丸形（999）。
- 交互：浅色 hover `accent .07`、pressed `accent .12`；深色 hover `.09`、pressed `.15`；键盘焦点环沿用 `AppFocusRing`；输入焦点使用 accent 边框 + 3px 28% 光环。焦点 overlay 保持 `.18`。
- 色板保护：A/B 的 `ColorScheme.fromSeed` 继续用改蓝之前的旧强调色作 seed，再覆盖 primary 系列为 Mist；这样 `onSurfaceVariant`、`secondaryContainer`、`tertiaryContainer` 等非强调派生角色不会跟着变蓝。C 的 seed 仍是当前暖色 accent。
- 标题字体：A 的 display/headline/titleLarge/titleMedium/titleSmall 继续用 `ZhiYueSerif`（由 `serifTitles` 控制）；B/C 无衬线；B 的等宽数字保留。这些不是结构变体。
- 现有功能不得回归：导入/删除/分类/收藏/多选/拖拽、AI 线程、全文搜索、设置保存、阅读器导航/缩放/翻页/批注/对照、页面配色独立性。
- 公共入口遵守既有语义：从页面进入详情用 `push`（Android 返回可回退）；返回书库用 `navigateBack`；书库图标/标题按钮在书库页点击不改变路由。
- 旧 `SkinSpec` 结构变体在 Task 6 整体删除，不在主题任务里提前删除；中间每个提交都必须通过当时的测试。
- 不修改 `docs/design/ui-unification-prototype.html`（已提交的设计参考）。

## File Structure

| 文件 | 责任 / 任务 |
|---|---|
| Modify `lib/core/theme/app_skin.dart` | Mist、统一几何/阴影、`cardShadow`；Task 6 删除结构变体 enum/字段 |
| Modify `lib/core/theme/app_theme.dart` | seed 保留、交互色、输入/按钮/分段/chip 组件主题；Task 2 |
| Create `lib/core/theme/halo_input_border.dart` | 自定义 `InputBorder`，绘制 focus halo；Task 2 |
| Create `lib/core/widgets/nav_pill_button.dart` | 36px 导航/图标胶囊按钮；Task 3 |
| Create `lib/core/widgets/page_header.dart` | 24px 页面标题 + 当前页图标 + 副标题；Task 3 |
| Create `lib/core/widgets/app_panel.dart` | 16px 圆角、surface、hairline、panelShadow 的统一面板；Task 3 |
| Create `lib/features/library/library_drawer_key.dart` | 共享 `GlobalKey<ScaffoldState>` provider；Task 5 |
| Modify `lib/core/widgets/search_field.dart` | 固定 36/40 搜索框高度；Task 2 |
| Modify `lib/features/settings/widgets/settings_widgets.dart` | 标签移到输入框上方、单行 36、多行自然增高；Task 2 |
| Modify `lib/features/ai/widgets/ai_composer_field.dart` | 单行最小高度 38；Task 2 |
| Modify `lib/features/ai/pages/ai_conversations_page.dart` | 二级页页头、桌面双栏统一面板；Task 4 |
| Modify `lib/features/search/search_page.dart` | 二级页页头、40px 主搜索框；Task 4 |
| Modify `lib/features/settings/settings_page.dart` | 二级页页头、860 最大宽度、页面边距；Task 4 |
| Modify `lib/router/app_router.dart` | 非阅读器窗栏标题统一「智阅」；Task 5 加紧凑菜单 |
| Modify `lib/features/shell/app_title_bar.dart` | 窗栏 surface 底色与 hairline；Task 4；Task 5 加菜单入口 |
| Modify `lib/features/library/library_page.dart` | 停靠式骨架、四按钮标题、工具栏、抽屉、导入 FAB；Task 5 |
| Modify `lib/features/library/widgets/category_rail.dart` | 底部设置/明暗；Task 5；Task 6 分类导航、移除重复入口、统一激活样式 |
| Modify `lib/features/library/widgets/library_filter_bar.dart` | Task 5 只用于工具栏；Task 6 改 `SegmentedButton` 并删除旧变体 |
| Modify `lib/features/library/widgets/book_tile.dart` | Task 6 全书卡样式、封面圆角/阴影、移除变体 |
| Modify `lib/features/library/widgets/book_grid.dart` | Task 5 可配置左右边距；Task 6 卡片高度 |
| Delete `lib/features/library/widgets/floating_panels.dart` | Task 6 删除（不再有调用者） |
| Modify `lib/features/reader/widgets/reader_toolbar.dart` | Task 7 统一底栏颜色/底线 |
| Modify `lib/features/reader/widgets/overlay_panel.dart` | Task 7 统一面板底色 |
| Modify `lib/core/widgets/app_overlay.dart` | Task 7 去掉旧按钮形态回退与 Golden 回退 |
| Modify `lib/core/theme/layout_metrics.dart` | Task 6 卡片高度；Task 7 删除不再引用的旧圆角/阴影/栏宽/页边距 helper |
| Modify `lib/features/settings/widgets/appearance_section.dart` | 皮肤说明文字去掉「组件风格」；Task 2 |
| Modify `lib/core/widgets/text_input_dialog.dart` | 标签移到字段上方、单行 36；Task 2 |
| Modify `scripts/visual/skin_screenshots_test.dart` | 注释/截图说明随统一卡片更新；Task 8 |
| Modify `docs/superpowers/specs/2026-12-25-app-skins-design.md`、`README.md`、`docs/PRODUCT.md`、`docs/FEATURES.md`、`docs/design/skins/README.md` | Task 8 文档与验收清单 |
| Create `test/theme_components_test.dart` | 主题组件、输入高度、focus halo、分段高度；Task 2 |
| Create `test/shared_chrome_widgets_test.dart` | `NavPillButton` / `PageHeader` / `AppPanel`；Task 3 |
| Create `test/page_chrome_test.dart` | 二级页页头与只显示当前页图标；Task 4 |
| Create `test/library_shell_test.dart` | 书库骨架、紧凑菜单/抽屉、导入 FAB；Task 5 |
| Modify `test/app_skin_test.dart`、`test/app_skin_components_test.dart`、`test/library_filter_test.dart`、`test/library_design_test.dart`、`test/book_card_size_test.dart`、`test/layout_metrics_test.dart`、`test/overlay_style_test.dart`、`test/settings_skin_test.dart`、`test/ai_surfaces_skin_test.dart`、`test/skin_interaction_test.dart`、`test/reader_chrome_skin_test.dart`、`test/shell_title_test.dart`、`test/settings_chrome_test.dart`、`test/title_bar_test.dart`、`test/icon_unification_test.dart`、`test/search_page_test.dart`、`test/ai_ui_test.dart` | 各任务更新对应断言；见各 Task |

---

### Task 1: 雾蓝 token、统一几何与阴影、交互色

**Files:**
- Modify: `lib/core/theme/app_skin.dart`
- Modify: `lib/core/theme/app_theme.dart`（仅 seed 策略与 interaction 颜色）
- Modify: `test/app_skin_test.dart`、`test/overlay_style_test.dart`、`test/app_skin_components_test.dart`（只改 token 期望）

**Interfaces:**
- Produces: `SkinColors.cardShadow`（`List<BoxShadow>`）；`SkinSpec.cardShadow`；所有皮肤共享 `radiusSmall 6 / radiusMedium 10 / radiusPanel 16 / cardRadius 12`；A/B accent/onAccent/accentContainer/onAccentContainer 为 Mist；`AppTheme.forSkin` 签名不变。
- 保留：五个结构变体 enum 与 `SkinSpec` 字段（Task 6 删除）；`serifTitles`；C 全部颜色与暖色 accent。

- [ ] **Step 1: 写失败测试。** 修改 `test/app_skin_test.dart`：

Replace the accent expectations with:

```dart
expect(SkinColors.of(AppSkin.editorial, Brightness.light).accent,
    const Color(0xFF3F6E9E));
expect(SkinColors.of(AppSkin.editorial, Brightness.dark).accent,
    const Color(0xFF8FB6DF));
expect(SkinColors.of(AppSkin.graphite, Brightness.light).accent,
    const Color(0xFF3F6E9E));
expect(SkinColors.of(AppSkin.graphite, Brightness.dark).accent,
    const Color(0xFF8FB6DF));
// C keeps the warm palette untouched.
expect(SkinColors.of(AppSkin.warm, Brightness.light).accent,
    const Color(0xFFC2673F));
```

Replace the old cover-shadow assertion with unified-geometry assertions and add this test after the token test:

```dart
test('all skins share geometry and shadow shape', () {
  for (final skin in AppSkin.values) {
    for (final brightness in Brightness.values) {
      final c = SkinColors.of(skin, brightness);
      expect(c.radiusSmall, 6, reason: '${skin.name}/${brightness.name} small');
      expect(c.radiusMedium, 10);
      expect(c.radiusPanel, 16);
      expect(c.cardRadius, 12);
      expect(c.panelShadow, hasLength(1));
      expect(c.cardShadow, hasLength(1));
      expect(c.coverShadow, hasLength(1));
      expect(c.panelShadow.single.offset,
          Offset(0, brightness == Brightness.light ? 12 : 14));
      expect(c.panelShadow.single.blurRadius,
          brightness == Brightness.light ? 30 : 36);
      expect(c.cardShadow.single.offset, const Offset(0, 6));
      expect(c.cardShadow.single.blurRadius, 16);
      expect(c.coverShadow.single.offset, const Offset(0, 4));
      expect(c.coverShadow.single.blurRadius, 10);
    }
  }
});

test('Mist only repaints accent roles; other scheme roles keep their seed',
    () {
  const legacySeed = {
    (AppSkin.editorial, Brightness.light): Color(0xFFB23A2E),
    (AppSkin.editorial, Brightness.dark): Color(0xFFD2604F),
    (AppSkin.graphite, Brightness.light): Color(0xFFB8791F),
    (AppSkin.graphite, Brightness.dark): Color(0xFFE0A458),
  };
  for (final skin in AppSkin.values) {
    for (final brightness in Brightness.values) {
      final theme = AppTheme.forSkin(skin, brightness,
          palette: ReadingPalette.paper);
      final seed = legacySeed[(skin, brightness)] ??
          SkinColors.of(skin, brightness).accent;
      final base = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
      );
      expect(theme.colorScheme.primary,
          SkinColors.of(skin, brightness).accent);
      expect(theme.colorScheme.onSurfaceVariant, base.onSurfaceVariant,
          reason: '${skin.name}/${brightness.name} muted');
      expect(theme.colorScheme.secondaryContainer, base.secondaryContainer);
      expect(theme.colorScheme.tertiaryContainer, base.tertiaryContainer);
    }
  }
});
```

Update the radius expectations:

```dart
// old: expect(SkinSpec.of(...).radiusSmall, 2/4/10)
expect(SkinSpec.of(AppSkin.editorial, Brightness.light).radiusSmall, 6);
expect(SkinSpec.of(AppSkin.graphite, Brightness.light).radiusSmall, 6);
expect(SkinSpec.of(AppSkin.warm, Brightness.dark).radiusSmall, 6);
// old: expect(c.extension<SkinSpec>()!.panelRadius, 20)
expect(c.extension<SkinSpec>()!.panelRadius, 16);
```

Replace the interaction test body with:

```dart
final isLight = brightness == Brightness.light;
final hover = isLight ? 0.07 : 0.09;
final pressed = isLight ? 0.12 : 0.15;
expect(theme.hoverColor, accent.withValues(alpha: hover));
expect(theme.splashColor, accent.withValues(alpha: pressed));
expect(theme.highlightColor, accent.withValues(alpha: pressed));
expect(theme.focusColor, accent.withValues(alpha: 0.18));
```

In `test/overlay_style_test.dart`, change the expected panel radius map to all `16.0`. In `test/app_skin_components_test.dart`, change the editorial book-tile radius expectation from `6` to `10` (Task 6 will change the cover to `radiusSmall` 6).

- [ ] **Step 2: Run the failing tests.**

```bash
export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup CARGO_HOME="$PWD/build/cargo-home" PATH="$PWD/build/flutter-sdk/bin:$PATH"
flutter test --no-pub test/app_skin_test.dart test/overlay_style_test.dart
```

Expected: FAIL on old accents, radii, shadows, and interaction alphas.

- [ ] **Step 3: Implement tokens.** In `lib/core/theme/app_skin.dart`:
  - Replace A/B accent blocks with:

```dart
// editorial light
accent: Color(0xFF3F6E9E), onAccent: Color(0xFFFFFFFF),
accentContainer: Color(0xFFE5EFF8), onAccentContainer: Color(0xFF2B4A66),
// editorial dark
accent: Color(0xFF8FB6DF), onAccent: Color(0xFF14212E),
accentContainer: Color(0xFF223549), onAccentContainer: Color(0xFFDCEAF7),
// graphite light
accent: Color(0xFF3F6E9E), onAccent: Color(0xFFFFFFFF),
accentContainer: Color(0xFFE5EFF8), onAccentContainer: Color(0xFF2B4A66),
// graphite dark
accent: Color(0xFF8FB6DF), onAccent: Color(0xFF14212E),
accentContainer: Color(0xFF223549), onAccentContainer: Color(0xFFDCEAF7),
```

  - Set all six `SkinColors` entries to `radiusSmall: 6, radiusMedium: 10, radiusPanel: 16, cardRadius: 12`.
  - Use these exact shadow values (all remain `const`):

| entry | panelShadow | cardShadow | coverShadow |
|---|---|---|---|
| editorial light | `0x14000000`, 30, dy 12 | `0x11000000`, 16, dy 6 | `0x1F281E0F`, 10, dy 4 |
| editorial dark | `0x33000000`, 36, dy 14 | `0x33000000`, 16, dy 6 | `0x66000000`, 10, dy 4 |
| graphite light | `0x14000000`, 30, dy 12 | `0x12000000`, 16, dy 6 | `0x14000000`, 10, dy 4 |
| graphite dark | `0x40000000`, 36, dy 14 | `0x33000000`, 16, dy 6 | `0x33000000`, 10, dy 4 |
| warm light | `0x1A3C2814`, 30, dy 12 | `0x1A3C2814`, 16, dy 6 | `0x1A3C2814`, 10, dy 4 |
| warm dark | `0x40000000`, 36, dy 14 | `0x33000000`, 16, dy 6 | `0x52000000`, 10, dy 4 |

  Example entry shape:

```dart
panelShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 30, offset: Offset(0, 12))],
cardShadow: [BoxShadow(color: Color(0x11000000), blurRadius: 16, offset: Offset(0, 6))],
coverShadow: [BoxShadow(color: Color(0x1F281E0F), blurRadius: 10, offset: Offset(0, 4))],
```

  - Add `required this.cardShadow` to `SkinColors` constructor; `final List<BoxShadow> panelShadow, cardShadow, coverShadow;`; include in `==` via `listEquals` and in `hashCode` via `Object.hashAll`.
  - Add `required this.cardShadow` to `SkinSpec`, its field, `SkinSpec.of` (`cardShadow: t.cardShadow`), `copyWith` (`List<BoxShadow>? cardShadow`), `==` and `hashCode`. Keep the five variant fields for now.
  - Update the class comments to point to the new spec.

- [ ] **Step 4: Implement AppTheme seed and interaction colors.** In `lib/core/theme/app_theme.dart`:

```dart
// Keep the pre-Mist accent as the seed. fromSeed derives secondaryContainer,
// tertiaryContainer, onSurfaceVariant and other neutral roles from it; the
// spec says only accent tokens change, so these roles must stay as they were.
final seed = switch ((skin, brightness)) {
  (AppSkin.editorial, Brightness.light) => const Color(0xFFB23A2E),
  (AppSkin.editorial, Brightness.dark) => const Color(0xFFD2604F),
  (AppSkin.graphite, Brightness.light) => const Color(0xFFB8791F),
  (AppSkin.graphite, Brightness.dark) => const Color(0xFFE0A458),
  _ => t.accent, // warm keeps its own accent; C's palette is unchanged
};
final seeded = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
```

and:

```dart
final hoverAlpha = brightness == Brightness.light ? 0.07 : 0.09;
final pressedAlpha = brightness == Brightness.light ? 0.12 : 0.15;
...
hoverColor: t.accent.withValues(alpha: hoverAlpha),
splashColor: t.accent.withValues(alpha: pressedAlpha),
highlightColor: t.accent.withValues(alpha: pressedAlpha),
focusColor: t.accent.withValues(alpha: 0.18),
```

- [ ] **Step 5: Run targeted tests and fix token expectations only.**

```bash
flutter test --no-pub test/app_skin_test.dart test/overlay_style_test.dart test/app_skin_components_test.dart test/settings_skin_test.dart
```

- [ ] **Step 6: Run the full suite.**

```bash
flutter analyze --no-pub
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
git status --short
```

Expected: all tests pass. Do not remove variant enums in this task.

- [ ] **Step 7: Commit.**

```bash
git add lib/core/theme/app_skin.dart lib/core/theme/app_theme.dart test/app_skin_test.dart test/overlay_style_test.dart test/app_skin_components_test.dart
git commit -m "feat(theme): unify skin geometry and switch A/B accents to Mist

Shared radii and shadow geometry replace the per-skin structural values.
The old accent stays as the color-scheme seed so only accent roles turn
blue and neutral/semantic roles keep their previous hue. C keeps its
existing warm palette and accent."
```

---

### Task 2: 统一输入、按钮、分段与焦点光环

**Files:**
- Create: `lib/core/theme/halo_input_border.dart`
- Modify: `lib/core/theme/app_theme.dart`
- Modify: `lib/core/widgets/search_field.dart`
- Modify: `lib/features/settings/widgets/settings_widgets.dart`
- Modify: `lib/features/ai/widgets/ai_composer_field.dart`
- Modify: `lib/features/settings/widgets/appearance_section.dart`（说明文字去掉「组件风格」）
- Modify: `lib/core/widgets/text_input_dialog.dart`（标签移到字段上方；单行 36）
- Test: `test/theme_components_test.dart`（新）、`test/settings_skin_test.dart`、`test/overlay_style_test.dart`、`test/ai_surfaces_skin_test.dart`、`test/skin_interaction_test.dart`、`test/app_skin_components_test.dart`

**Interfaces:**
- Produces: `class HaloOutlineInputBorder extends OutlineInputBorder` with `haloColor`, `haloWidth = 3`; `DebouncedSearchField({double height = 36})`; `SettingsTextField` labels above single-line fields (36 high) and natural height for multi-line; `AiComposerField` uses a 38 minimum for single-line.
- `AppTheme` component themes become skin-independent apart from palette; `SegmentedButtonThemeData` gives 36 high controls with radius 10 and selected `accentContainer`/`onAccentContainer`.

- [ ] **Step 1: Write the failing component tests.** Create `test/theme_components_test.dart` with:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/halo_input_border.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/search_field.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

ThemeData _theme(AppSkin skin, Brightness b) =>
    AppTheme.forSkin(skin, b, palette: readingPaletteFor(ReadingTheme.paper));

Color _expectedHalo(AppSkin skin, Brightness b) {
  if (skin == AppSkin.warm) {
    return SkinColors.of(skin, b).accent.withValues(alpha: 0.28);
  }
  return (b == Brightness.light
          ? const Color(0xFF93B4D4)
          : const Color(0xFF8FB6DF))
      .withValues(alpha: 0.28);
}

void main() {
  for (final skin in AppSkin.values) {
    for (final b in Brightness.values) {
      test('${skin.name}/${b.name}: input + button + segmented themes', () {
        final theme = _theme(skin, b);
        final colors = SkinColors.of(skin, b);
        final input = theme.inputDecorationTheme;
        expect(input.filled, isTrue);
        expect(input.fillColor, colors.card);
        expect(input.border, isA<OutlineInputBorder>());
        expect(
          (input.border! as OutlineInputBorder).borderRadius,
          BorderRadius.circular(10),
        );
        final focused = input.focusedBorder;
        expect(focused, isA<HaloOutlineInputBorder>());
        final halo = focused! as HaloOutlineInputBorder;
        expect(halo.borderSide.color, colors.accent);
        expect(halo.haloColor, _expectedHalo(skin, b));
        expect(halo.haloWidth, 3);

        final filled = theme.filledButtonTheme.style!.shape!.resolve({});
        expect(filled, isA<StadiumBorder>());
        final outlined = theme.outlinedButtonTheme.style!.shape!.resolve({});
        expect(outlined, isA<StadiumBorder>());
        final chipSide = theme.chipTheme.side;
        expect(chipSide?.color, colors.hairline);
        final chipShape = theme.chipTheme.shape;
        expect(chipShape, isA<RoundedRectangleBorder>());

        final segmented = theme.segmentedButtonTheme.style!;
        expect(segmented.shape!.resolve({}), isA<RoundedRectangleBorder>());
        expect(segmented.backgroundColor!.resolve({WidgetState.selected}),
            colors.accentContainer);
        expect(segmented.backgroundColor!.resolve({}), colors.card);
        expect(segmented.foregroundColor!.resolve({WidgetState.selected}),
            colors.onAccentContainer);
        expect(segmented.minimumSize!.resolve({})?.height, 36);
        expect(segmented.tapTargetSize, MaterialTapTargetSize.shrinkWrap);
      });

      testWidgets('${skin.name}/${b.name}: segmented control is 36 high',
          (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: _theme(skin, b),
          home: Scaffold(
            body: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('导航')),
                ButtonSegment(value: 2, label: Text('文件夹')),
                ButtonSegment(value: 3, label: Text('标签')),
              ],
              selected: const {1},
              showSelectedIcon: false,
              onSelectionChanged: (_) {},
            ),
          ),
        ));
        expect(tester.getSize(find.byType(SegmentedButton<int>)).height, 36);
      });
    }
  }

  testWidgets('search field accepts 36 and 40 heights', (tester) async {
    for (final height in [36.0, 40.0]) {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: DebouncedSearchField(
                hint: '搜索',
                height: height,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ));
      expect(tester.getSize(find.byType(DebouncedSearchField)).height, height);
    }
  });

  testWidgets('settings field puts its label above a 36 high single line',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SettingsTextField(controller: controller, label: '接口地址'),
      ),
    ));
    expect(find.text('接口地址'), findsOneWidget);
    expect(tester.getSize(find.byType(TextField)).height, 36);
  });
}
```

  Update existing tests:
  - `test/settings_skin_test.dart`: input theme border branch → all `OutlineInputBorder`; all fields `filled == true`.
  - `test/overlay_style_test.dart`: same; input dialog field may still use floating `labelText` (unchanged), but theme border is Outline and filled true for every skin.
  - `test/ai_surfaces_skin_test.dart`: composer field theme border is Outline for every skin.
  - `test/skin_interaction_test.dart`: primary `FilledButton` focus ring is a pill for every skin; text button ring uses `radiusMedium`.
  - `test/app_skin_components_test.dart`: search field decorator border is `OutlineInputBorder` and filled true for every skin.

- [ ] **Step 2: Run failures.**

```bash
flutter test --no-pub test/theme_components_test.dart test/settings_skin_test.dart test/overlay_style_test.dart
```

Expected: failures for missing halo border, underline inputs, old button shapes, label placement, heights.

- [ ] **Step 3: Add the halo border.** Create `lib/core/theme/halo_input_border.dart`:

```dart
import 'dart:ui' show Canvas, Paint, Path;

import 'package:flutter/material.dart';

/// An [OutlineInputBorder] that paints a 3px translucent halo outside the
/// field's 1px accent border. The halo is part of the border because
/// Material's InputDecorationTheme has no box-shadow token.
class HaloOutlineInputBorder extends OutlineInputBorder {
  const HaloOutlineInputBorder({
    super.borderSide,
    super.borderRadius,
    super.gapPadding,
    required this.haloColor,
    this.haloWidth = 3,
  });

  final Color haloColor;
  final double haloWidth;

  @override
  HaloOutlineInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) =>
      HaloOutlineInputBorder(
        borderSide: borderSide ?? this.borderSide,
        borderRadius: borderRadius ?? this.borderRadius,
        gapPadding: gapPadding ?? this.gapPadding,
        haloColor: haloColor,
        haloWidth: haloWidth,
      );

  @override
  HaloOutlineInputBorder scale(double t) => HaloOutlineInputBorder(
        borderSide: borderSide.scale(t),
        borderRadius: borderRadius * t,
        gapPadding: gapPadding * t,
        haloColor: haloColor,
        haloWidth: haloWidth * t,
      );

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    if (haloWidth > 0 && haloColor.a > 0) {
      final inner = borderRadius.resolve(textDirection).toRRect(rect);
      final outer = inner.inflate(haloWidth);
      canvas.drawDRRect(outer, inner, Paint()..color = haloColor);
    }
    super.paint(
      canvas,
      rect,
      gapStart: gapStart,
      gapExtent: gapExtent,
      gapPercentage: gapPercentage,
      textDirection: textDirection,
    );
  }
}
```

  The subclass must override both `copyWith` and `scale`; otherwise Material's internal copy loses the halo. (Verified against the installed Flutter SDK.)

- [ ] **Step 4: Replace the component themes.** In `lib/core/theme/app_theme.dart`:

```dart
Color focusHalo(AppSkin skin, Brightness b, Color accent) {
  if (skin == AppSkin.warm) return accent.withValues(alpha: 0.28);
  return (b == Brightness.light
          ? const Color(0xFF93B4D4)
          : const Color(0xFF8FB6DF))
      .withValues(alpha: 0.28);
}
```

  Use the following shapes (pseudocode of the final theme blocks):

```dart
final inputRadius = radiusMedium;
final idleBorder = OutlineInputBorder(
  borderRadius: inputRadius,
  borderSide: BorderSide(color: t.hairline),
);
...
chipTheme: ChipThemeData(
  shape: RoundedRectangleBorder(borderRadius: radiusSmall),
  side: BorderSide(color: t.hairline),
  backgroundColor: t.card,
  selectedColor: t.accentContainer,
  labelStyle: TextStyle(color: t.text, fontSize: 13),
  secondaryLabelStyle: TextStyle(color: t.onAccentContainer, fontSize: 13),
),
filledButtonTheme: FilledButtonThemeData(
  style: FilledButton.styleFrom(
    backgroundColor: t.accent,
    foregroundColor: t.onAccent,
    shape: const StadiumBorder(),
  ),
),
outlinedButtonTheme: OutlinedButtonThemeData(
  style: OutlinedButton.styleFrom(
    foregroundColor: t.text,
    side: BorderSide(color: t.hairline),
    shape: const StadiumBorder(),
  ),
),
inputDecorationTheme: InputDecorationTheme(
  isDense: true,
  filled: true,
  fillColor: t.card,
  hintStyle: TextStyle(color: t.muted, fontSize: 13),
  labelStyle: TextStyle(color: t.muted),
  floatingLabelStyle: TextStyle(color: t.accent),
  border: idleBorder,
  enabledBorder: idleBorder,
  focusedBorder: HaloOutlineInputBorder(
    borderRadius: inputRadius,
    borderSide: BorderSide(color: t.accent),
    haloColor: focusHalo(skin, brightness, t.accent),
  ),
  prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 32),
  suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 32),
),
segmentedButtonTheme: SegmentedButtonThemeData(
  style: ButtonStyle(
    visualDensity: const VisualDensity(vertical: -1),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 14),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: radiusMedium),
    ),
    side: WidgetStatePropertyAll(BorderSide(color: t.hairline)),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? t.accentContainer
          : t.card,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? t.onAccentContainer
          : t.muted,
    ),
    overlayColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.pressed)
          ? t.accent.withValues(alpha: pressedAlpha)
          : states.contains(WidgetState.hovered)
              ? t.accent.withValues(alpha: hoverAlpha)
              : null,
    ),
  ),
),
```

  Add `errorBorder` / `focusedErrorBorder` using `OutlineInputBorder` with `t.error` and `radiusMedium`. The verified height recipe is `visualDensity: VisualDensity(vertical: -1)` + `tapTargetSize: shrinkWrap` + minimum 36; default SegmentedButton is 48 on this SDK.

  In `lib/features/settings/widgets/appearance_section.dart`, change the skin description from `界面皮肤（配色、字体与组件风格）；阅读页配色在下方单独设置` to `界面皮肤（配色与字体）；结构与圆角三套皮肤共用；阅读页配色在下方单独设置`.

- [ ] **Step 5: Fix the shared fields.**
  - `DebouncedSearchField`: add `this.height = 36` and `final double height`; wrap the TextField in `SizedBox(height: widget.height, ...)` and set `contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0)` plus `prefixIconConstraints` / `suffixIconConstraints` sized for 32 high. If the layout still exceeds the target, set the decoration's `constraints: BoxConstraints.tightFor(height: widget.height)` instead of the outer SizedBox. The visible result must be exactly 36/40.
  - `SettingsTextField`: move the label above the field (`Column` with label text at `labelMedium`, `onSurfaceVariant`, w600, 6px gap). Remove `labelText` from the decoration. For `maxLines == 1`, set the decoration's `constraints: BoxConstraints.tightFor(height: 36)` and horizontal content padding 12; for multi-line, keep natural height and vertical padding 10. Keep the existing vertical padding of 6 around the column.
  - `AiComposerField`: keep `border: null` on its decoration so the theme owns chrome; set the decoration's `constraints: BoxConstraints(minHeight: 38)` for the single-line case and `maxLines` behavior unchanged. Do not use a fixed max height because Shift+Enter can grow the field.
  - `TextInputDialog`: when `widget.label != null`, render the label above the field (`labelMedium`, `onSurfaceVariant`, w600, 6px gap) instead of `InputDecoration.labelText`. For `maxLines == 1`, use the same 36px tight field constraint and horizontal padding 12; multi-line keeps natural height. Keep the dialog title/actions and controller behavior unchanged. Update `test/overlay_style_test.dart` to find the label as text rather than `decoration.labelText` and to expect the 36px field height for the single-line case.

- [ ] **Step 6: Run all tests.**

```bash
flutter test --no-pub test/theme_components_test.dart test/settings_skin_test.dart test/overlay_style_test.dart test/ai_surfaces_skin_test.dart test/skin_interaction_test.dart test/app_skin_components_test.dart
flutter analyze --no-pub
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
```

  Expected: all green. If the 36px field test fails due to a suffix `IconButton` minimum height, reduce that icon's `visualDensity` or wrap it in a 32px `SizedBox`; do not relax the test.

- [ ] **Step 7: Commit.**

```bash
git add lib/core/theme/halo_input_border.dart lib/core/theme/app_theme.dart lib/core/widgets/search_field.dart lib/core/widgets/text_input_dialog.dart lib/features/settings/widgets/settings_widgets.dart lib/features/ai/widgets/ai_composer_field.dart lib/features/settings/widgets/appearance_section.dart test/theme_components_test.dart test/settings_skin_test.dart test/overlay_style_test.dart test/ai_surfaces_skin_test.dart test/skin_interaction_test.dart test/app_skin_components_test.dart
git commit -m "feat(theme): unify inputs, buttons and segmented controls

All skins now use boxed card-filled inputs with a shared focus halo,
pill primary buttons, 36px segmented controls and the same chip chrome.
The halo is painted by a custom InputBorder because Material has no
shadow token for input focus."
```

---

### Task 3: 共享导航按钮、页面标题与统一面板

**Files:**
- Create: `lib/core/widgets/nav_pill_button.dart`
- Create: `lib/core/widgets/page_header.dart`
- Create: `lib/core/widgets/app_panel.dart`
- Test: `test/shared_chrome_widgets_test.dart`

**Interfaces:**
- Produces:
  - `NavPillButton({String? label, IconData? icon, VoidCallback? onPressed, String? tooltip, bool selected = false, bool emphasizeTitle = false, String? semanticLabel})`
  - `PageHeader({String title, String? subtitle, IconData? currentIcon, String? currentIconTooltip, Widget? trailing})`
  - `AppPanel({Widget child, Color? color, double? radius, bool shadow = true, bool border = true})`
- `NavPillButton` is exactly 36 high (icon-only 36×36), radius 10, 20px icon, card background + hairline at rest, `accentContainer` + `onAccentContainer` when selected, accent border on interactive hover, theme hover/pressed overlays, and `AppFocusRing` around interactive buttons. The home title/library buttons and the current-page icon use no-op callbacks so all four home pills and the current secondary-page icon share the same hover/pressed/focus behavior; `PageHeader` therefore passes `onPressed: () {}` for its selected current icon. The widget still supports `onPressed: null` for a purely informational pill.

- [ ] **Step 1: Write failing widget tests.** Create `test/shared_chrome_widgets_test.dart`. Cover:
  - Icon-only button is 36×36, has a 20px icon, selected background is `theme.colorScheme.primaryContainer`, selected icon color is `onPrimaryContainer`, and a tap calls the callback.
  - Title button has `Text('我的书库')` at fontSize 20; with the editorial theme its fontFamily is `ZhiYueSerif`, with graphite it is not.
  - Tab focus finds `AppFocusRing`/focus ring on an interactive button.
  - Hovering with a mouse changes the border to `colorScheme.primary` (use `tester.createGesture(kind: PointerDeviceKind.mouse)` and `moveTo(tester.getCenter(find.byType(NavPillButton)))`).
  - `PageHeader(title: 'AI 对话', subtitle: '按书查看历史对话', currentIcon: LucideIcons.sparkles, currentIconTooltip: 'AI 对话')` renders title `headlineSmall`, subtitle, one selected sparkles pill, and no other page icons. `PageHeader(title: '设置')` has no icon.
  - `AppPanel` has radius 16, `surfaceContainerLow` fill, hairline border and `panelShadow`; a child is clipped to the rounded shape.

  Example base pump:

```dart
Widget host(Widget child, {AppSkin skin = AppSkin.editorial}) => MaterialApp(
  theme: AppTheme.forSkin(skin, Brightness.light,
      palette: readingPaletteFor(ReadingTheme.paper)),
  home: Scaffold(body: child),
);
```

- [ ] **Step 2: Run and confirm failure.**

```bash
flutter test --no-pub test/shared_chrome_widgets_test.dart
```

- [ ] **Step 3: Implement `NavPillButton`.** Use an `AnimatedContainer` for the 140ms border/background transition and an `InkWell` for hover, pressed and tap behavior:

```dart
class NavPillButton extends StatefulWidget {
  const NavPillButton({
    super.key,
    this.label,
    this.icon,
    this.onPressed,
    this.tooltip,
    this.selected = false,
    this.emphasizeTitle = false,
    this.semanticLabel,
  }) : assert(label != null || icon != null);
  ...
}

class _NavPillButtonState extends State<NavPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spec = theme.extension<SkinSpec>();
    final radius = BorderRadius.circular(spec?.radiusMedium ?? 10);
    final interactive = widget.onPressed != null;
    final background = widget.selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final foreground =
        widget.selected ? scheme.onPrimaryContainer : scheme.onSurface;
    final borderColor = widget.selected
        ? scheme.primaryContainer
        : (interactive && _hovered ? scheme.primary : scheme.outlineVariant);
    final style = (widget.emphasizeTitle
            ? theme.textTheme.titleLarge?.copyWith(fontSize: 20, height: 1.0)
            : theme.textTheme.labelLarge)
        ?.copyWith(color: foreground);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.icon != null) Icon(widget.icon, size: 20, color: foreground),
        if (widget.label != null) ...[
          if (widget.icon != null) const SizedBox(width: 6),
          Text(widget.label!, maxLines: 1, style: style),
        ],
      ],
    );
    Widget touchable = Padding(
      padding: widget.label != null
          ? const EdgeInsets.symmetric(horizontal: 12)
          : EdgeInsets.zero,
      child: Center(child: content),
    );
    if (interactive) {
      touchable = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onPressed,
          onHover: (v) => setState(() => _hovered = v),
          child: touchable,
        ),
      );
    }
    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      height: 36,
      width: widget.label == null ? 36 : null,
      decoration: BoxDecoration(
        color: background,
        borderRadius: radius,
        border: Border.all(color: borderColor),
      ),
      child: touchable,
    );
    final labelled = Tooltip(
      message: widget.tooltip ?? widget.label ?? widget.semanticLabel ?? '',
      child: pill,
    );
    final semantic = Semantics(
      button: interactive,
      selected: widget.selected,
      label: widget.semanticLabel ?? widget.tooltip,
      child: labelled,
    );
    return interactive
        ? AppFocusRing(borderRadius: radius, child: semantic)
        : semantic;
  }
}
```

  Important checks:
  - Keep the width at 36 for an icon-only pill; allow auto width for a label.
  - Use `theme.colorScheme.surfaceContainerHighest` for the card base and `outlineVariant` for the hairline; do not read `SkinColors` directly.
  - Use `theme.colorScheme.primaryContainer`/`onPrimaryContainer` for the selected state; these are mapped to the skin's `accentContainer`/`onAccentContainer`.
  - When `onPressed` is null there must be no `InkWell` / focus stop; the selected icon is an accessible current-page marker.
  - `emphasizeTitle` is only for the home title button.

- [ ] **Step 4: Implement `PageHeader`.**

```dart
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.currentIcon,
    this.currentIconTooltip,
    this.trailing,
  }) : assert(currentIcon == null || trailing == null);

  final String title;
  final String? subtitle;
  final IconData? currentIcon;
  final String? currentIconTooltip;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(height: 1.1),
            ),
            if (currentIcon != null)
              NavPillButton(
                icon: currentIcon,
                tooltip: currentIconTooltip ?? title,
                selected: true,
                onPressed: () {},
              ),
            if (trailing != null) trailing!,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
```

- [ ] **Step 5: Implement `AppPanel`.**

```dart
class AppPanel extends StatelessWidget {
  const AppPanel({
    super.key,
    required this.child,
    this.color,
    this.radius,
    this.shadow = true,
    this.border = true,
  });

  final Widget child;
  final Color? color;
  final double? radius;
  final bool shadow;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final r = BorderRadius.circular(radius ?? spec?.panelRadius ?? 16);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? theme.colorScheme.surfaceContainerLow,
        borderRadius: r,
        border: border
            ? Border.all(
                color: spec?.hairline ?? theme.colorScheme.outlineVariant,
              )
            : null,
        boxShadow: shadow ? (spec?.panelShadow ?? const <BoxShadow>[]) : const [],
      ),
      child: ClipRRect(borderRadius: r, child: child),
    );
  }
}
```

  Put the shadow on the outer `DecoratedBox`, not inside the `ClipRRect` (otherwise it is clipped).

- [ ] **Step 6: Run tests, full gates, commit.**

```bash
flutter test --no-pub test/shared_chrome_widgets_test.dart
flutter analyze --no-pub
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
git add lib/core/widgets/nav_pill_button.dart lib/core/widgets/page_header.dart lib/core/widgets/app_panel.dart test/shared_chrome_widgets_test.dart
git commit -m "feat(ui): add shared nav pills, page headers and AppPanel

These are the building blocks for the unified home title row, the
secondary page headers and the AI two-pane panel, so the three surfaces
cannot drift into separate button or panel definitions."
```

---


### Task 4: 二级页页头与窗口栏标题契约

**Files:**
- Modify: `lib/features/ai/pages/ai_conversations_page.dart`
- Modify: `lib/features/search/search_page.dart`
- Modify: `lib/features/settings/settings_page.dart`
- Modify: `lib/features/shell/app_title_bar.dart`
- Modify: `lib/router/app_router.dart`
- Test: `test/shell_title_test.dart`、`test/settings_chrome_test.dart`、`test/app_skin_components_test.dart`、`test/search_page_test.dart`、`test/ai_ui_test.dart`、新增 `test/page_chrome_test.dart`

**Interfaces:**
- Consumes: `NavPillButton`、`PageHeader`、`AppPanel`（Task 3）；统一输入/按钮主题（Task 2）。
- Produces: 非阅读器窗口栏标题统一为 `智阅`；二级页页头由 `PageHeader` 承担；页面内标题不再与窗口栏重复。AI 桌面双栏使用 `AppPanel`；搜索主输入框高 40；设置内容最大宽度 860。
- 紧凑 AI 对话子视图保留「返回列表 + 对话标题」的返回条，作为子视图头部，不叠第二层 `PageHeader`。AI 对话列表根页、搜索页、设置页始终有 `PageHeader`。

- [ ] **Step 1: Write/update failing tests.**

`test/shell_title_test.dart`:

```dart
expect(titleBarInfoFor('/library'), (title: '智阅', showBack: false));
expect(titleBarInfoFor('/settings'), (title: '智阅', showBack: true));
expect(titleBarInfoFor('/search'), (title: '智阅', showBack: true));
expect(titleBarInfoFor('/ai-chat'), (title: '智阅', showBack: true));
// Reader remains book title / 阅读器 fallback.
expect(titleBarInfoFor('/reader/1'), (title: '阅读器', showBack: true));
```

Create `test/page_chrome_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:rbwa/app.dart';
import 'package:rbwa/core/widgets/page_header.dart';
import 'package:rbwa/router/app_router.dart';

import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/data/repositories/translation_repository.dart';

import 'helpers/fake_ai_repo.dart';
import 'helpers/fake_settings.dart';
import 'helpers/fake_translation_repo.dart';
import 'helpers/widget_harness.dart';

void main() {
  testWidgets('secondary page headers carry only their own icon', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
        settingsRepositoryProvider.overrideWithValue(FakeSettings()),
        translationRepositoryProvider
            .overrideWithValue(FakeTranslationRepo()),
        seededViewer(const ViewerState(loading: false, error: null)),
      ],
      child: const RbwaApp(),
    ));
    await tester.pump();

    Future<void> go(String path) async {
      appRouter.go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    await go('/ai-chat');
    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.text('AI 对话'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.sparkles),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('返回书库'), findsOneWidget);

    await go('/search');
    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.text('全文搜索'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.search),
      ),
      findsOneWidget,
    );

    await go('/settings');
    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.sparkles),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.search),
      ),
      findsNothing,
    );
    expect(find.text('智阅'), findsOneWidget);
  });
}
```

Update `test/settings_chrome_test.dart` so it expects the shell title `智阅` and the page header title `设置` separately, still exactly one back arrow and no AppBar. Add to `test/search_page_test.dart` (and import `PageHeader`):

```dart
expect(find.byType(PageHeader), findsOneWidget);
expect(find.text('全文搜索'), findsOneWidget); // only the header now
```

Add to the AI page test in `test/ai_ui_test.dart` (and import `PageHeader`):

```dart
expect(find.byType(PageHeader), findsOneWidget);
expect(
  find.descendant(
    of: find.byType(PageHeader),
    matching: find.byIcon(LucideIcons.sparkles),
  ),
  findsOneWidget,
);
```

Update the title-bar skin group in `test/app_skin_components_test.dart`: all skins expect `scheme.surfaceContainerLow` and a hairline border; remove the warm no-rule branch.

- [ ] **Step 2: Run failures.**

```bash
flutter test --no-pub test/shell_title_test.dart test/page_chrome_test.dart test/settings_chrome_test.dart test/search_page_test.dart test/ai_ui_test.dart
```

- [ ] **Step 3: Change the title-bar contract.**

`lib/router/app_router.dart`:

```dart
final title = switch (destination) {
  ShellDestination.reader => (trimmedTitle == null || trimmedTitle.isEmpty)
      ? '阅读器'
      : trimmedTitle,
  _ => '智阅',
};
```

Keep `showBack: destination != ShellDestination.library`.

`lib/features/shell/app_title_bar.dart`:

```dart
final spec = theme.extension<SkinSpec>();
final surface = scheme.surfaceContainerLow;
final ruleColor = spec?.hairline ?? scheme.outlineVariant;
```

Use `surface` for the desktop and touch containers and always paint a 1px bottom `ruleColor`. Remove the `spec?.skin == AppSkin.warm ? null : ...` branch. In the touch branch, center the title with a 48px trailing spacer so it lines up with the leading back button:

```dart
if (PlatformHost.current.touch) {
  if (!showBack) return const SizedBox.shrink();
  return SafeArea(
    bottom: false,
    child: Container(
      height: 44,
      decoration: BoxDecoration(
        color: surface,
        border: Border(bottom: BorderSide(color: ruleColor)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(LucideIcons.arrowLeft, size: 20),
            tooltip: '返回书库',
            onPressed: () => navigateBack(appRouter),
          ),
          Expanded(
            child: Center(
              child: Text(
                title,
                style: theme.textTheme.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    ),
  );
}
```

Desktop uses the same `surface`/`ruleColor`.

- [ ] **Step 4: Add secondary page headers.**

**AI page** (`lib/features/ai/pages/ai_conversations_page.dart`) — keep `compact = PlatformHost.current.compactUi(width)`, define:

```dart
final width = MediaQuery.sizeOf(context).width;
final compact = PlatformHost.current.compactUi(width);
final pagePadding = isCompactWidth(width) ? 16.0 : 24.0;
final header = PageHeader(
  title: 'AI 对话',
  subtitle: '按书查看历史对话',
  currentIcon: LucideIcons.sparkles,
  currentIconTooltip: 'AI 对话',
);
```

For `compact && selected == null`, return a `Scaffold` with `SafeArea` → `Column` → padded `header`, `SizedBox(height: 12)`, `Expanded(child: _threadList(threads, compact: true))`. For `compact && selected != null`, keep the existing back-bar + conversation column unchanged. For the desktop path:

```dart
return Material(
  color: Theme.of(context).colorScheme.surface,
  child: Padding(
    padding: EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 12),
        Expanded(
          child: AppPanel(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _threadList(threads, compact: false),
                Expanded(
                  child: selected == null
                      ? const _NoSelection()
                      : _conversation(selected),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  ),
);
```

Refactor `_threadList` so compact returns only the list (the Scaffold now lives in `build`), and desktop returns the 280px list with a right-side hairline, no opaque background:

```dart
if (!compact) {
  return SizedBox(
    width: 280,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: list,
    ),
  );
}
return list;
```

The `AppPanel` supplies the surface, border, radius and shadow. Update the old comment about painting the page's own surface.

**Search page** (`lib/features/search/search_page.dart`):

```dart
final width = MediaQuery.sizeOf(context).width;
final side = isCompactWidth(width) ? 16.0 : 24.0;
return Scaffold(
  body: SafeArea(
    child: Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(side, 16, side, 0),
          child: const PageHeader(
            title: '全文搜索',
            subtitle: '搜索文字版页面与已扫描页面',
            currentIcon: LucideIcons.search,
            currentIconTooltip: '全文搜索',
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side, 12, side, 8),
          child: DebouncedSearchField(
            hint: '搜索全文…（文字版 PDF 与已扫描页面）',
            autofocus: true,
            height: 40,
            onChanged: _run,
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    ),
  ),
);
```

Remove the duplicate `title: '全文搜索'` from the initial `EmptyState` (keep the icon and message). Apply the same 16/24 side padding in `_ResultsList`'s outer ListView so results align with the header. Keep the search field's height 40.

**Settings page** (`lib/features/settings/settings_page.dart`):

```dart
final compact = isCompactWidth(MediaQuery.sizeOf(context).width);
final side = compact ? 16.0 : 24.0;
return Scaffold(
  body: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860),
      child: ListView(
        padding: EdgeInsets.fromLTRB(side, 16, side, 28),
        children: [
          const PageHeader(title: '设置', subtitle: '外观、阅读器与 AI'),
          const SizedBox(height: 12),
          // existing appearance / reader / AI children unchanged
        ],
      ),
    ),
  ),
);
```

Do not add an `AppBar`; the window bar is the only back affordance.

- [ ] **Step 5: Run targeted tests, then full gates.**

```bash
flutter test --no-pub test/shell_title_test.dart test/page_chrome_test.dart test/settings_chrome_test.dart test/search_page_test.dart test/ai_ui_test.dart test/app_skin_components_test.dart
flutter analyze --no-pub
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
```

- [ ] **Step 6: Commit.**

```bash
git add lib/features/ai/pages/ai_conversations_page.dart lib/features/search/search_page.dart lib/features/settings/settings_page.dart lib/features/shell/app_title_bar.dart lib/router/app_router.dart test/shell_title_test.dart test/page_chrome_test.dart test/settings_chrome_test.dart test/search_page_test.dart test/ai_ui_test.dart test/app_skin_components_test.dart
git commit -m "feat(ui): unify secondary page headers and window-bar titles

The window bar now carries only 智阅 (book title in the reader), while
each secondary page owns its 24px title and, where applicable, its one
current-page icon. Search gets a 40px main field and settings an 860px
content column."
```

---

### Task 5: 书库停靠式骨架、四按钮标题、抽屉菜单与导入 FAB

**Files:**
- Create: `lib/features/library/library_drawer_key.dart`
- Modify: `lib/features/library/library_page.dart`
- Modify: `lib/features/library/widgets/category_rail.dart`（只加底部工具区；导航内容与激活样式留到 Task 6）
- Modify: `lib/features/library/widgets/book_grid.dart`（可配置左右边距）
- Modify: `lib/features/shell/app_title_bar.dart`（菜单入口）
- Modify: `lib/router/app_router.dart`（紧凑菜单接线）
- Test: new `test/library_shell_test.dart`; update `test/app_skin_components_test.dart`、`test/library_filter_test.dart`、`test/layout_metrics_test.dart`、`test/icon_unification_test.dart`、`test/title_bar_test.dart`

**Interfaces:**
- Consumes: `NavPillButton`（Task 3）；`AppFocusRing`、`AppTheme` token（Task 1/2）；window bar title contract（Task 4）。
- Produces: `libraryScaffoldKeyProvider`（`Provider<GlobalKey<ScaffoldState>>`）；`AppTitleBar({VoidCallback? onMenu, String menuTooltip = '打开书库分类'})`；书库 Scaffold 的 drawer key 与窗口栏菜单共用；`BookGrid.horizontalPadding`；分类栏底部「设置 / 明暗」工具区。Task 6 再移除分类栏旧导航项与结构变体。

- [ ] **Step 1: Write failing tests.**

Create `test/library_shell_test.dart` with three groups:

1. **Wide skeleton** — pump `LibraryPage` (with `_EmptyBooks` provider override) at 1280×820 inside `ProviderScope`/`MaterialApp`. Assert:
   - `find.byType(CategoryRail)` findsOne; `find.byType(FloatingPanels)` findsNothing; `find.byType(PanelSurface)` findsNothing.
   - Exactly four `NavPillButton`s in the home header. The title button's `Text('我的书库')` uses `theme.textTheme.titleLarge` with fontSize 20 and the skin's title family. The library icon, sparkles icon, and search icon are all present; the library icon is selected.
   - The count text (`共 0 本`) is present below the title row.
   - The toolbar search field is below the title row and has one format filter with labels `全部格式 / PDF / 图片`.
   - No header-level theme/settings/import buttons: `find.byTooltip('切换主题')` and `find.byTooltip('设置')` find nothing; the import entry is the bottom-right FAB key `import-button`.
   - The import button is a `FilledButton` with height 44; its right and bottom edges are ~24px from the page edges at this size.
2. **Compact menu** — at 640×800 pump `RbwaApp` (overrides: `seededViewer`, `FakeSettings`), pump until settled; expect the window bar menu tooltip `打开书库分类`; tap it; expect a `Drawer` containing `CategoryRail` and the `所有文档` entry. Also verify at 1280 the same tooltip is absent.
3. **Rail footer** — pump `CategoryRail(width: 240)` inside a `ProviderScope` with `FakeSettings`; expect both `设置` and `明暗`; tapping `明暗` flips `themeControllerProvider` from light to dark (read via `ProviderScope.containerOf`).

Update:
- `test/app_skin_components_test.dart` "library page header skin wiring": title style now `titleLarge` at 20; count remains `labelMedium`; import button is always `FilledButton`; search field uses `OutlineInputBorder` / filled true.
- `test/library_filter_test.dart` rail test: footer now contains `设置` (replace the old "设置不存在" expectation); keep AI/search checks for Task 6.
- `test/layout_metrics_test.dart` shelf width helper: desktop is `window - 208 - 24*2`, compact is `window - 16*2`; remove the outer 16/8 floating-panel gaps. Keep expected column counts (5-column landscape tablet, 3-column portrait tablet, 5-column 1280 desktop, 2-column 360 phone).
- `test/title_bar_test.dart`: add a widget test that an `AppTitleBar(onMenu: ...)` shows the menu icon and invokes the callback; the existing route test remains.
- `test/icon_unification_test.dart`: allow 18px only for `category_rail.dart` (the approved compact footer icons) and update the doc comment:

```dart
bool allowed(String path, int n) =>
    n == 16 || n == 20 || n == 24 || n >= 40 ||
    (path.endsWith('category_rail.dart') && n == 18);
```

  Update the existing call from `allowed(n)` to `allowed(f.path, n)` and adjust the guard comment to mention the compact footer exception.

- [ ] **Step 2: Run failures.**

```bash
flutter test --no-pub test/library_shell_test.dart test/app_skin_components_test.dart test/library_filter_test.dart test/layout_metrics_test.dart test/title_bar_test.dart test/icon_unification_test.dart
```

- [ ] **Step 3: Shared drawer key.**

Create `lib/features/library/library_drawer_key.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared by the library Scaffold and the shell's compact window-bar menu.
final libraryScaffoldKeyProvider = Provider<GlobalKey<ScaffoldState>>(
  (ref) => GlobalKey<ScaffoldState>(debugLabel: 'library-scaffold'),
);
```

- [ ] **Step 4: Add the window-bar menu.**

`AppTitleBar` gets:

```dart
const AppTitleBar({
  super.key,
  this.title = '智阅',
  this.showBack = false,
  this.onMenu,
  this.menuTooltip = '打开书库分类',
});
final VoidCallback? onMenu;
final String menuTooltip;
```

Desktop left slot precedence: `showBack` → back button; else `onMenu != null` → `IconButton(icon: Icon(LucideIcons.menu, size: 20), tooltip: menuTooltip, onPressed: onMenu)`; else `SizedBox(width: 8)`. Touch branch: hide only when both `!showBack && onMenu == null`; otherwise show the same leading button, centered title and trailing 48px spacer. Keep the Task 4 surface/hairline.

`lib/router/app_router.dart`:

```dart
import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/features/library/library_drawer_key.dart';
...
final compact = isCompactWidth(MediaQuery.sizeOf(context).width);
final showMenu = destination == ShellDestination.library && compact;
...
return AppTitleBar(
  title: info.title,
  showBack: info.showBack,
  onMenu: showMenu
      ? () => ref.read(libraryScaffoldKeyProvider).currentState?.openDrawer()
      : null,
);
```

(The reader touch suppression already returns an empty widget before this point; do not show a menu there.)

- [ ] **Step 5: Restructure `LibraryPage`.**

Remove the imports for `floating_panels.dart`, `platform_host.dart`, and `theme_controller.dart` (theme toggle moves to the rail footer). Keep `app_skin.dart` because the docked shell needs `SkinSpec` for the rail hairline; keep file picker, go_router, NavPillButton, library providers, etc. `PageHeader` is not used by the home header.

Build:

```dart
final width = MediaQuery.sizeOf(context).width;
final compact = isCompactWidth(width);
final scaffoldKey = ref.watch(libraryScaffoldKeyProvider);
final allBooks = ref.watch(libraryBooksProvider).valueOrNull;
final shownBooks = ref.watch(filteredBooksProvider);
final scheme = Theme.of(context).colorScheme;
final spec = Theme.of(context).extension<SkinSpec>();
final selecting = ref.watch(librarySelectionProvider.select((s) => s.active));
final side = compact ? 16.0 : 24.0;

final body = Column(
  children: [
    _LibraryHeader(
      total: allBooks?.length,
      shown: shownBooks.length,
      horizontalPadding: side,
    ),
    _LibraryToolbar(horizontalPadding: side),
    Expanded(child: _Body(onBookTap: (b) => _openBook(context, ref, b))),
  ],
);

return Scaffold(
  key: scaffoldKey,
  backgroundColor: scheme.surface,
  drawer: compact
      ? Drawer(
          width: 280,
          backgroundColor: scheme.surfaceContainerLow,
          child: SafeArea(child: const CategoryRail(width: 280)),
        )
      : null,
  body: compact
      ? body
      : Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(
                  right: BorderSide(
                    color: spec?.hairline ?? scheme.outlineVariant,
                  ),
                ),
              ),
              child: const CategoryRail(width: 208),
            ),
            Expanded(child: body),
          ],
        ),
  floatingActionButton: selecting
      ? null
      : Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: _ImportButton(onPressed: () => _import(context, ref)),
        ),
  bottomNavigationBar: const LibrarySelectionBar(),
);
```

`_LibraryHeader`:

```dart
class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    required this.total,
    required this.shown,
    required this.horizontalPadding,
  });
  final int? total;
  final int shown;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = total == null
        ? null
        : (total != shown ? '$shown / $total 本' : '共 $total 本');
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 16, horizontalPadding, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NavPillButton(
                label: '我的书库',
                tooltip: '我的书库',
                emphasizeTitle: true,
                onPressed: () {},
              ),
              NavPillButton(
                icon: LucideIcons.library,
                tooltip: '书库',
                selected: true,
                onPressed: () {},
              ),
              NavPillButton(
                icon: LucideIcons.sparkles,
                tooltip: 'AI 对话',
                onPressed: () => context.push('/ai-chat'),
              ),
              NavPillButton(
                icon: LucideIcons.search,
                tooltip: '全文搜索',
                onPressed: () => context.push('/search'),
              ),
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                subtitle,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
```

The title button is a deliberate no-op (`() {}`), so the count/filter state stays; its text uses `titleLarge` at 20 (the skin's title font).

`_LibraryToolbar`:

```dart
class _LibraryToolbar extends ConsumerWidget {
  const _LibraryToolbar({required this.horizontalPadding});
  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 12, horizontalPadding, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final searchWidth =
              constraints.maxWidth < 420 ? constraints.maxWidth : 420.0;
          return Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: searchWidth,
                child: DebouncedSearchField(
                  hint: '搜索书名…',
                  onChanged: (value) => ref
                      .read(libraryFilterProvider.notifier)
                      .setSearchQuery(value),
                ),
              ),
              const LibraryFilterBar(),
            ],
          );
        },
      ),
    );
  }
}
```

`_ImportButton` becomes:

```dart
Tooltip(
  message: '导入文档',
  child: FilledButton.icon(
    key: const Key('import-button'),
    onPressed: onPressed,
    icon: const Icon(LucideIcons.plus, size: 20),
    label: const Text('导入'),
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    ),
  ),
)
```

Remove `_PanelHeader`, `LibraryFilterHeader` usage, and `_toggleTheme`. `_ImportButton` no longer branches on `SkinButtonStyle`.

Add to `BookGrid`:

```dart
const BookGrid({..., this.horizontalPadding = Golden.s21});
final double horizontalPadding;
```

Use `widget.horizontalPadding` inside the layout builder for the left/right grid padding. `LibraryPage` passes `side`. Keep the bottom FAB clearance and top spacing.

- [ ] **Step 6: Add the category-rail footer.**

Append a fixed footer after the `Expanded` list in `CategoryRail`:

```dart
const _RailFooter(),
```

Use a `ConsumerWidget` footer with `EdgeInsets.fromLTRB(8, 8, 8, 10)` and a top hairline:

```dart
Container(
  decoration: BoxDecoration(
    color: theme.colorScheme.surfaceContainerLow,
    border: Border(
      top: BorderSide(color: spec?.hairline ?? scheme.outlineVariant),
    ),
  ),
  padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
  child: Row(
    children: [
      Expanded(
        child: _RailFooterButton(
          icon: LucideIcons.settings,
          label: '设置',
          onTap: () {
            Scaffold.maybeOf(context)?.closeDrawer();
            context.push('/settings');
          },
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _RailFooterButton(
          icon: LucideIcons.sunMoon,
          label: '明暗',
          onTap: () {
            final mode = ref.read(themeControllerProvider);
            final platform = MediaQuery.platformBrightnessOf(context);
            final effective = mode == ThemeMode.system
                ? platform
                : (mode == ThemeMode.dark
                    ? Brightness.dark
                    : Brightness.light);
            ref
                .read(themeControllerProvider.notifier)
                .set(toggledThemeMode(mode, effective));
          },
        ),
      ),
    ],
  ),
)
```

`_RailFooterButton` is 38 high, radius 10, transparent base, icon 18 + 6 gap + label at `labelMedium`/`onSurfaceVariant`; wrap in `Material`/`InkWell` so hover/pressed use the shared accent tints. Do not use any other icon size in this footer.

- [ ] **Step 7: Run tests and fix only skeleton-related expectations.**

```bash
flutter test --no-pub test/library_shell_test.dart test/app_skin_components_test.dart test/library_filter_test.dart test/layout_metrics_test.dart test/title_bar_test.dart test/icon_unification_test.dart
flutter analyze --no-pub
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
```

Notes:
- The old `FloatingPanels` widget and its standalone tests still exist after this task; only the library page no longer uses them. Task 6 deletes them.
- The category rail still shows AI/search entries and old activation styles until Task 6; do not update those tests here.
- The title row uses four `NavPillButton`s; the count remains visible even when there are zero books.

- [ ] **Step 8: Commit.**

```bash
git add lib/features/library/library_drawer_key.dart lib/features/library/library_page.dart lib/features/library/widgets/category_rail.dart lib/features/library/widgets/book_grid.dart lib/features/shell/app_title_bar.dart lib/router/app_router.dart test/library_shell_test.dart test/app_skin_components_test.dart test/library_filter_test.dart test/layout_metrics_test.dart test/title_bar_test.dart test/icon_unification_test.dart
git commit -m "feat(library): dock the sidebar, add the four-button title row and compact drawer menu

The home title is now a nav pill followed by library/AI/search pills;
the category rail is docked with settings/brightness at its bottom, the
import action stays bottom-right, and the window-bar menu opens the
category drawer on narrow windows. The shell shares the library
Scaffold key so the menu works from above the page."
```

---


### Task 6: 书库组件统一与旧结构变体删除

**Files:**
- Modify: `lib/core/theme/app_skin.dart`（删除五个结构变体 enum 与对应 `SkinSpec` 字段）
- Modify: `lib/features/library/widgets/category_rail.dart`
- Modify: `lib/features/library/widgets/library_filter_bar.dart`
- Modify: `lib/features/library/widgets/book_tile.dart`
- Modify: `lib/features/library/widgets/book_grid.dart`
- Modify: `lib/core/theme/layout_metrics.dart`
- Modify: `lib/core/widgets/app_overlay.dart`（删除 `SkinButtonStyle` 回退）
- Delete: `lib/features/library/widgets/floating_panels.dart`
- Test: `test/app_skin_test.dart`、`test/app_skin_components_test.dart`、`test/library_filter_test.dart`、`test/library_design_test.dart`、`test/book_card_size_test.dart`、`test/layout_metrics_test.dart`、`test/library_shell_test.dart`、`test/library_ui_test.dart`（仅几何改动时）

**Interfaces:**
- Consumes: `SegmentedButtonThemeData`（Task 2）；`NavPillButton`/`PageHeader`（Task 3）；docked library shell（Task 5）。
- Produces: 所有皮肤共用一套分类栏激活样式（`onAccentContainer` 文字 + 3px accent 左指示条）、一套格式分段控件、全书卡样式和统一网格高度；`SkinSearchStyle` / `SkinFilterStyle` / `SkinRailStyle` / `SkinBookTileStyle` / `SkinButtonStyle` 及 `SkinSpec` 的对应字段全部删除。分类栏导航包含「分类」列表与已有分类，不再有 AI 对话/全文搜索入口。
- `BookTile` 永远输出 `Key('book-card')`；封面圆角 `radiusSmall` 6，封面阴影 `coverShadow`，卡片圆角 `cardRadius` 12、内边距 10、hairline 边、`cardShadow`。
- `Golden.cellHeightFor` 改为计入卡片内边距和卡片内文字间距；封面宽 = 卡片宽 - 20。

- [ ] **Step 1: Write/update failing tests.**
  - `test/app_skin_test.dart`: delete the "structural variants follow the spec table" test and any use of the five variant enums. Keep token/equality tests; after removing fields, `SkinSpec` copyWith still supports `radiusSmall`.
  - `test/app_skin_components_test.dart`: replace the three `... style variants` groups with unified groups:
    - For every skin, the selected `CategoryRail` row has exactly one `Key('rail-active-bar')`, no `rail-style-*` key, no active background, selected text color `theme.colorScheme.onPrimaryContainer`, and the rail no longer shows `AI 对话` / `全文搜索`.
    - For every skin, `LibraryFilterBar` is a `SegmentedButton<LibraryType>` with exactly the three labels; no `filter-tab` / `filter-chip` old keys.
    - For every skin, `BookTile` always has `book-card` (border hairline, padding 10, card radius/shadow, cover radius 6 + cover shadow), and no `book-bare-cover` / `book-flat-border`.
    - Remove the `FloatingPanels` group and import.
    - Keep the Task 4 title-bar group and Task 5 header group, updating only the assertions they own.
  - `test/library_filter_test.dart`: update the rail test: nav shows `所有文档 / 最近使用 / 我的收藏`, `小说` appears in the new nav categories; `AI 对话` and `全文搜索` are gone; footer shows `设置 / 明暗`; tapping a nav category selects it. The folder tab still reveals the categories list and create button.
  - `test/library_design_test.dart`: remove the `floating panel shell` group and `floating_panels.dart` import; change the shelf card group to expect `book-card`, `book-card` title sans, meta date/page count, and no overflow.
  - `test/library_shell_test.dart`: after deleting `FloatingPanels`/`PanelSurface` types, replace those two `find.byType(...)` assertions with a check of the docked structure (a `CategoryRail` and no `PanelSurface`-style rounded wrapper) or simply remove them; keep the four-button/import/footer assertions.
  - `test/book_card_size_test.dart`: cover width expectation becomes `cardWidth - 20` and cover height = that inner width / `Golden.coverRatio`; all existing equal-size and accessibility checks remain.
  - `test/layout_metrics_test.dart`: replace `textBlockHeight`-based expectations with the new card-aware cell height (see Step 4); keep grid column tests and update shelf width tests to the docked layout.
  - `test/icon_unification_test.dart` already allows 18 only for the footer (Task 5).

- [ ] **Step 2: Run failures.**

```bash
flutter test --no-pub test/app_skin_test.dart test/app_skin_components_test.dart test/library_filter_test.dart test/library_design_test.dart test/book_card_size_test.dart test/layout_metrics_test.dart
```

- [ ] **Step 3: Delete the variant API.**

In `lib/core/theme/app_skin.dart`, delete the five enums at lines 9–13 and every `SkinSpec` constructor parameter, field, switch assignment, `copyWith` argument, `==`/`hashCode` entry for `searchStyle`, `filterStyle`, `railStyle`, `bookTileStyle`, `buttonStyle`. In `lib/core/widgets/app_overlay.dart`, replace the `_actionFocusRadius` fallback:

```dart
return primary
    ? BorderRadius.circular(999)
    : BorderRadius.circular(spec?.radiusMedium ?? 10);
```

Ensure no `SkinSearchStyle` / `SkinFilterStyle` / `SkinRailStyle` / `SkinBookTileStyle` / `SkinButtonStyle` references remain in `lib/` or `test/`. The `SkinSpec` remains the color/typography/radius/shadow extension.

- [ ] **Step 4: Category rail.**

Replace `_Segmented` with:

```dart
SegmentedButton<_RailTab>(
  expandedInsets: EdgeInsets.zero,
  segments: const [
    ButtonSegment(value: _RailTab.nav, label: Text('导航')),
    ButtonSegment(value: _RailTab.folders, label: Text('文件夹')),
    ButtonSegment(value: _RailTab.tags, label: Text('标签')),
  ],
  selected: {_tab},
  showSelectedIcon: false,
  onSelectionChanged: (s) => setState(() => _tab = s.first),
)
```

Remove the old pill-stack and `_railStyleOf`/`_railColors`/`_railRadius` helpers. Create one `_RailRow` with:

- height 36 (use vertical padding 8 and text line height; no icon), radius `radiusSmall` (6), transparent base, `Material`/`InkWell` hover/pressed from theme;
- a leading 3px × 18px bar: selected `scheme.primary`, otherwise transparent, keyed `rail-active-bar` only when selected;
- label `bodyMedium`, selected color `scheme.onPrimaryContainer` + w600, unselected `scheme.onSurfaceVariant`; no full-row accent background (drag-target hover may use a soft accentContainer tint);
- text-only rows (no library/history/heart icons).

**Navigation tab contents:**
- `所有文档 / 最近使用 / 我的收藏` (the existing views).
- A hairline, a small `分类` section label, then each category from `categoriesProvider` rendered with `_FolderTile`-like drag/long-press rows. Reuse the same rename/delete helpers as the folder tab; extract the existing `_create`, `_rename`, `_confirmDelete` methods into shared top-level/helper functions used by both `_NavList` and `_FolderList`.
- Remove the AI 对话 and 全文搜索 rows.
- If categories are empty/loading/error, show the existing system views and no empty category block (do not add fake entries).

`_FolderTile` must use `_RailRow` for its visual rendering so the active bar and text colors match; the `DragTarget<Book>` wrapper remains and preserves drop-to-classify + long-press rename/delete.

- [ ] **Step 5: Filter bar.**

Rewrite `LibraryFilterBar` to be only:

```dart
final filter = ref.watch(libraryFilterProvider);
final notifier = ref.read(libraryFilterProvider.notifier);
return SegmentedButton<LibraryType>(
  key: const Key('library-format-filter'),
  segments: const [
    ButtonSegment(value: LibraryType.all, label: Text('全部格式')),
    ButtonSegment(value: LibraryType.pdf, label: Text('PDF')),
    ButtonSegment(value: LibraryType.image, label: Text('图片')),
  ],
  selected: {filter.type},
  showSelectedIcon: false,
  onSelectionChanged: (s) => notifier.setType(s.first),
);
```

Delete `_underlineTabs`, `_pillChips`, and the public `LibraryFilterHeader`. Remove unused imports (`app_skin.dart`, `layout_metrics.dart` if no longer used). The theme supplies 36px height, radius 10, accentContainer selection and hairline.

- [ ] **Step 6: Book tile always-card.**

In `lib/features/library/widgets/book_tile.dart`:
- Remove `bookTileStyle` branching and `isFlat`/`isCard`.
- `coverRadius = BorderRadius.circular(spec?.radiusSmall ?? 6)`; `cardRadius = BorderRadius.circular(spec?.cardRadius ?? 12)`.
- Always wrap the cover in a `Container` with `coverShadow`, clipped with `coverRadius`; always use the card wrapper:
  ```dart
  Container(
    key: const Key('book-card'),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: spec?.cardColor ?? theme.colorScheme.surfaceContainerHighest,
      borderRadius: cardRadius,
      border: Border.all(color: spec?.hairline ?? theme.colorScheme.outlineVariant),
      boxShadow: spec?.cardShadow ?? const [],
    ),
    child: content,
  )
  ```
- Use `Golden.bookCardTitleGap` (4) and `Golden.bookCardMetaGap` (2) instead of the old `isCard ? ... : ...` gaps. Keep the fixed two-line title area, favorite heart, selection overlay, drag/context-menu behavior.
- Remove `book-bare-cover` / `book-flat-border` branches and keys. The indexing badge uses `spec.radiusSmall` (6), not `Golden.radiusSmall`.
- Update the cover/background style comments; no skin branching remains.

- [ ] **Step 7: Card-aware grid geometry.**

In `lib/core/theme/layout_metrics.dart`:

```dart
static const double bookCardPadding = 10;
static const double bookCardTitleGap = 4;
static const double bookCardMetaGap = 2;

static double cellHeightFor(double cardWidth, {double textScale = 1.0}) {
  final inner = (cardWidth - bookCardPadding * 2).clamp(0.0, double.infinity);
  return bookCardPadding * 2 +
      inner / coverRatio +
      bookCardTitleGap +
      titleLineHeight(null, textScale) * 2 +
      bookCardMetaGap +
      metaFontSize * 1.2 * textScale +
      2.0; // font-metric slack
}
```

Replace `textBlockHeight` usage with this formula; delete `textBlockHeight` once tests are updated. `BookGrid` keeps `mainAxisExtent: Golden.cellHeightFor(cardWidth, textScale: textScale)`. The tests in `layout_metrics_test` should assert the new card-aware height (including the 20px card padding and inner cover width). The book cover `AspectRatio` uses the inner width automatically because the card padding wraps it.

- [ ] **Step 8: Delete `FloatingPanels` and run tests.**

Delete `lib/features/library/widgets/floating_panels.dart`. Ensure no imports remain in `lib/` or `test/`. Run:

```bash
flutter analyze --no-pub
flutter test --no-pub test/app_skin_test.dart test/app_skin_components_test.dart test/library_filter_test.dart test/library_design_test.dart test/book_card_size_test.dart test/layout_metrics_test.dart test/library_shell_test.dart test/library_ui_test.dart
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
```

Fix any remaining overflow/width assertions caused by the card padding; do not relax cover aspect ratio or keyboard/hover/focus assertions.

- [ ] **Step 9: Commit.**

```bash
git add lib/core/theme/app_skin.dart lib/features/library/widgets/category_rail.dart lib/features/library/widgets/library_filter_bar.dart lib/features/library/widgets/book_tile.dart lib/features/library/widgets/book_grid.dart lib/core/theme/layout_metrics.dart lib/core/widgets/app_overlay.dart test/app_skin_test.dart test/app_skin_components_test.dart test/library_filter_test.dart test/library_design_test.dart test/book_card_size_test.dart test/layout_metrics_test.dart test/library_shell_test.dart test/library_ui_test.dart
git rm lib/features/library/widgets/floating_panels.dart
git commit -m "refactor(library): use one rail/filter/card structure on every skin

Removes the five SkinSpec structural variants and their branches. The
category rail now shows system views plus categories, uses the shared
active bar, and drops the duplicated AI/search entries. Filter and
format controls are one segmented control; every book is a card with a
6px cover radius and card-height geometry that accounts for padding."
```

---


### Task 7: 阅读器工具条、三级面板与旧度量清理

**Files:**
- Modify: `lib/features/reader/widgets/reader_toolbar.dart`
- Modify: `lib/features/reader/widgets/overlay_panel.dart`
- Modify: `lib/core/widgets/app_overlay.dart`
- Modify: `lib/core/theme/layout_metrics.dart`
- Test: `test/reader_chrome_skin_test.dart`、`test/overlay_style_test.dart`、`test/layout_metrics_test.dart`

**Interfaces:**
- Consumes: 统一 surface/hairline、`panelRadius 16`、`panelShadow`、Mist 交互色（Task 1/2）。
- Produces: 阅读器工具条在所有皮肤下使用 skin surface 与底部 hairline；窄屏 `OverlayPanel` 使用 surfaceContainerLow；`AppDialog`/`AppSheet` 在无 `SkinSpec` 时回退到 16px 而非旧的 Golden 18px；不再保留与规范冲突的 Golden 圆角/阴影/栏宽/页边距 helper。
- 三级浮层（`AppDialog`、`AppSheet`、AI 侧栏/结果卡、批注浮层、设置卡片）继续通过 `spec.panelRadius` / `spec.panelShadow` / `surfaceContainerLow` 取得统一外观，不新增第二套面板实现。

- [ ] **Step 1: Update failing tests.**
  - `test/reader_chrome_skin_test.dart`: for every skin, the reader toolbar decoration color is `theme.colorScheme.surfaceContainerLow`, and the bottom border is always present with width 1 and color `spec.hairline`. The `OverlayPanel` decoration color is `theme.colorScheme.surfaceContainerLow`.
  - `test/overlay_style_test.dart`: the panel radius/shadow expectations stay token-based (16 after Task 1); verify a no-`SkinSpec` fallback only where the test already covers it, with radius 16.
  - `test/layout_metrics_test.dart`: remove references to deleted helpers (`railWidthFor`, `pagePaddingFor`, `textBlockHeight`, legacy radii); keep grid/card coverage.

- [ ] **Step 2: Run failures.**

```bash
flutter test --no-pub test/reader_chrome_skin_test.dart test/overlay_style_test.dart test/layout_metrics_test.dart
```

- [ ] **Step 3: Reader toolbar and overlay panel.**

`ReaderToolbar`:

```dart
final ruleColor = spec?.hairline ?? theme.colorScheme.outlineVariant;
...
decoration: BoxDecoration(
  color: theme.colorScheme.surfaceContainerLow,
  border: Border(bottom: BorderSide(color: ruleColor)),
),
```

Remove the `spec?.skin == AppSkin.warm ? null : ...` branch and any now-unused `app_skin.dart` import if `SkinSpec` is no longer used. `OverlayPanel` changes its `BoxDecoration(color: theme.colorScheme.surface)` to `theme.colorScheme.surfaceContainerLow`.

- [ ] **Step 4: Clean legacy overlay fallbacks.**

In `lib/core/widgets/app_overlay.dart`:
- Dialog panel radius fallback: `spec?.panelRadius ?? 16`; shadow fallback `spec?.panelShadow ?? const <BoxShadow>[]`.
- Sheet top radius fallback: `spec?.panelRadius ?? 16`.
- `_actionFocusRadius`: use the button theme shapes; fallback to pill for primary and `spec?.radiusMedium ?? 10` for secondary. Remove any `SkinButtonStyle`/Golden radius references.
- Keep `appOverlayColor` and the border; no visual redesign.

- [ ] **Step 5: Remove stale layout helpers.**

In `lib/core/theme/layout_metrics.dart`, after the Task 6 card change and the Task 5 docked library, remove helpers that have no remaining references:
`headerHeight`, `radiusSmall`, `radiusMedium`, `radiusPanel`, `panelShadow`, `railWidthFor`, `pagePaddingFor` (and `textBlockHeight` if still present). Verify with:

```bash
grep -R "Golden\.\(headerHeight\|radiusSmall\|radiusMedium\|radiusPanel\|panelShadow\|railWidthFor\|pagePaddingFor\|textBlockHeight\)" lib test scripts --include='*.dart' || true
```

Keep `railDefaultWidth` (208), spacing ladder, cover ratio, grid solver, `titleLineHeight`, `cellHeightFor`, `bookCardPadding`, `bookCardTitleGap`, `bookCardMetaGap`. Update comments that still describe the floating-panel shell.

- [ ] **Step 6: Full gates and commit.**

```bash
flutter analyze --no-pub
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
git add lib/features/reader/widgets/reader_toolbar.dart lib/features/reader/widgets/overlay_panel.dart lib/core/widgets/app_overlay.dart lib/core/theme/layout_metrics.dart test/reader_chrome_skin_test.dart test/overlay_style_test.dart test/layout_metrics_test.dart
git commit -m "refactor(ui): finish surface unification and drop legacy metrics

Reader chrome now sits on the same surface token as the window bar, and
all panel fallbacks use the unified 16px radius. Removed the old radii,
shadow, rail-width and page-padding helpers so no component can drift
back to the pre-unification geometry."
```

---

### Task 8: 文档、截图验收、最终门禁与 AppImage

**Files:**
- Modify: `docs/superpowers/specs/2026-12-25-app-skins-design.md`（前置替代说明）
- Modify: `docs/superpowers/specs/2026-12-26-ui-unification-design.md`（状态更新）
- Modify: `README.md`
- Modify: `docs/PRODUCT.md`
- Modify: `docs/FEATURES.md`
- Modify: `docs/design/skins/README.md`
- Modify: `scripts/visual/skin_screenshots_test.dart`（注释/说明，不提交截图）

**Interfaces:**
- Consumes: Tasks 1–7 全部完成。
- Produces: 仓库文档与新设计一致；本地截图反映统一后的书库/设置界面；全量门禁通过；AppImage 重建。

- [ ] **Step 1: Update docs.**
  - At the top of `docs/superpowers/specs/2026-12-25-app-skins-design.md`, add:

    ```markdown
    > **后续变更（2026-12-26）**：全局标题栏、页面骨架、皮肤结构变体与旧度量已由
    > [`2026-12-26-ui-unification-design.md`](2026-12-26-ui-unification-design.md) 替代。
    > A/B 强调色改为雾蓝 Mist；三套皮肤共用骨架/组件/圆角/阴影，C 保留暖色强调与全部色板。
    > 本文件余下的配色、字体、迁移、阅读配色分层与字体子集仍有效。
    ```

  - Change the 2026-12-26 spec status line to `状态：已批准并实施（2026-12-26）`.
  - Replace the README skin bullet with text that says the three skins share one skeleton/components/radii/shadows and differ only in palette, title font and accent; A/B use Mist and C keeps its warm accent; the existing skin acceptance link remains.
  - Update the PRODUCT appearance row similarly (structure shared; A/B Mist; C warm) and keep the link to `docs/design/skins/README.md`.
  - Update FEATURES 8.1: title bar shows centered `智阅`, and the reader shows the current book title; the window bar has a back button on secondary pages/reader and no page title duplication.
  - Update FEATURES 8.12 to note the compact footer 18px icon exception (`书库分类栏底部 18px`), matching the updated icon guard.
  - Update `docs/design/skins/README.md` coverage and checklist:
    - Library coverage: docked 208px category rail with footer `设置 / 明暗`, four-button title row, search + format segmented filter, unified cards, bottom-right import, no floating panels.
    - Settings coverage: 860px column with page header.
    - Remove old per-skin variant checks (rail activation, filter style, card variant, import button shape, title bar rule, input underline/box/pill differences).
    - Add checks: A/B Mist accents; C warm accent; only current page icon on secondary pages; reader window-bar title/no library sidebar; reader toolbar unified; 36/40/38 input heights; bottom-right import; compact window-bar menu/drawer; settings/theme footer.
    - Keep appearance persistence, reading-palette independence, A serif / B-C sans, B tabular figures, and all existing behavior checks.
  - Update the `scripts/visual/skin_screenshots_test.dart` top comments from "book-card variants" to unified cards and from old header to the new skeleton. The harness must still produce 12 images at the existing paths.

- [ ] **Step 2: Generate and inspect local screenshots.**

```bash
scripts/render_skin_screenshots.sh
ls -lh build/screenshots/ | tail -20
```

  Inspect at least `library-editorial-light.png`, `library-graphite-dark.png`, `library-warm-light.png`, `settings-editorial-light.png`, and `settings-warm-dark.png`. Confirm:
  - No overflow/black holes; four-button home title row; docked rail; footer; cards; import bottom-right.
  - A/B blue accent; C warm accent; B sans title / A serif title.
  - Settings page has its own header, no duplicate back arrow, no AppBar.
  - Do not commit any PNG.

- [ ] **Step 3: Final gates.**

```bash
flutter analyze --no-pub
flutter test --no-pub
git checkout -- pubspec.lock 2>/dev/null || true
git status --short
```

  Expected: analyze reports zero issues; all tests pass; working tree only has the docs changes you intend to commit. Ensure `pubspec.lock` is not modified and no screenshots are tracked.

- [ ] **Step 4: Rebuild the AppImage.**

```bash
export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup CARGO_HOME="$PWD/build/cargo-home" PATH="$PWD/build/flutter-sdk/bin:$PATH"
RBWA_OCR_MODELS_SRC="$PWD/android/app/src/main/assets/models" bash scripts/build_retain_bundle.sh
ls -lh dist/ZhiYue-1.1.0-retainpdf-x86_64.AppImage
```

  If this build runs long, run it as the managed background job for this step and wait for its exit code before claiming completion. The AppImage is a local build artifact, not a status file to commit.

- [ ] **Step 5: Commit docs.**

```bash
git add README.md docs/PRODUCT.md docs/FEATURES.md docs/design/skins/README.md docs/superpowers/specs/2026-12-25-app-skins-design.md docs/superpowers/specs/2026-12-26-ui-unification-design.md scripts/visual/skin_screenshots_test.dart
git commit -m "docs: align skin and UI docs with the unified Mist design

The old skin spec now points forward for title bar, skeleton and
structural variants. README/product/features and the manual acceptance
checklist describe the unified home, secondary headers, reader chrome
and the 18px compact footer exception. Screenshot acceptance is still
local-only."
```

  Do not add `build/screenshots/` or `pubspec.lock`.

- [ ] **Step 6: Final cross-check (controller).**
  - `git log --oneline -8` shows the eight task commits; `git status --short` is clean.
  - The AppImage timestamp is newer than the final code commit.
  - Spec acceptance items 1–10 are covered by: Task 1 (Mist/geometry), Task 2 (component/focus), Task 3 (shared controls), Task 4 (secondary headers/title contract), Task 5 (home row/rail skeleton/footer/import/menu), Task 6 (unified rail/filter/cards and variant removal), Task 7 (reader/panels/legacy), Task 8 (docs, screenshots, gates, AppImage).

---

## Self-review checklist (completed while writing)

- **Spec coverage:** §2 nav decisions → Tasks 4–6; §3.1 window bar → Task 4; §3.2 home → Tasks 5–6; §3.3 secondary → Tasks 2–4; §3.4 reader → Task 7; §3.5 tertiary → Tasks 1–3, 7; §4.1 geometry → Tasks 1–2, 5–7; §4.2 Mist → Task 1; §4.3 fonts → Tasks 1–2; §4.4 interaction → Tasks 1–2; §5 skin differences → Tasks 1, 6; §7 acceptance → Tasks 8.
- **No placeholders:** Every implementation/test step names exact files, signatures or expected failures; no "TBD" or "similar to Task N" instructions.
- **Type consistency:** `NavPillButton.label/icon/onPressed/tooltip/selected/emphasizeTitle`, `PageHeader.title/subtitle/currentIcon/currentIconTooltip/trailing`, `AppPanel.child/color/radius/shadow/border`, `libraryScaffoldKeyProvider`, `AppTitleBar.onMenu`, `DebouncedSearchField.height`, `BookGrid.horizontalPadding`, `Golden.bookCard*` are defined in the task that first produces them and reused verbatim later.
