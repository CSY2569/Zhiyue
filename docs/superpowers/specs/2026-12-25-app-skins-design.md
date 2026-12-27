# 三套应用皮肤（纸本编辑 / 石墨工具 / 暖纸手账）—— 设计规格

> **后续变更（2026-12-26）**：全局标题栏、页面骨架、皮肤结构变体与旧度量已由
> [`2026-12-26-ui-unification-design.md`](2026-12-26-ui-unification-design.md) 替代。
> A/B 强调色改为雾蓝 Mist；三套皮肤共用骨架/组件/圆角/阴影，C 保留暖色强调与全部色板。
> 本文件余下的配色、字体、迁移、阅读配色分层与字体子集仍有效。
>
> **后续变更（2026-12-27）**：新增第四套皮肤「透蓝」（`AppSkin.glass`），见
> [`2026-12-27-glass-skin-design.md`](2026-12-27-glass-skin-design.md)。
> 本规格对前三套的配色、标题字体、字段与迁移约束继续有效。

> 日期：2026-12-25 · 分支：main · 状态：设计已批准，待实施

## 1. 背景与目标

用户认为当前 Material 3 默认观感"太丑"，选定三套设计方向并要求**全部实现为可切换皮肤**：
A 纸本编辑、B 石墨工具、C 暖纸手账。皮肤决定界面气质（配色、字体、圆角、组件款式），
**阅读页的渲染配色（纸白/羊皮纸/暗夜）保持独立**，互不干扰。

**已确认决策**：
- 皮肤只管界面；阅读主题继续独立管理 PDF 页面渲染与夜读反色。
- 字体：内置思源宋体子集（仅标题/展示），正文与数字用系统字体；预计 +2~4MB。
- 默认皮肤：A 纸本编辑。
- 不做：功能/信息架构变更、自定义强调色、皮肤编辑器、换图标库、重效果（毛玻璃/粒子）。

## 2. 主题模型

| 设置 | 存储键 | 取值 | 作用 |
|---|---|---|---|
| 皮肤 | `app_skin`（新） | `editorial` / `graphite` / `warm` | 界面设计语言（配色/字体/圆角/组件款式） |
| 明暗 | `theme`（既有） | `light` / `dark` / `system` | 界面与皮肤的明暗变体 |
| 页面配色 | `reading_theme`（既有） | `auto` / `paper` / `parchment` / `night` | 仅 PDF 页面渲染（tint / 夜读反色矩阵） |

**解析链**：`app.dart` 计算 `brightness`（ThemeMode + 系统亮度）与 `effectiveReading =
resolveReadingTheme(choice, mode, platform)`；构建
`AppTheme.forSkin(skin, brightness, palette: readingPaletteFor(effectiveReading))`。
`ReadingPalette` 仍作为 ThemeExtension 挂在主题上（目前仅 `themed_page_image` 消费其
`pageTint` / `nightMatrix`；其余画布字段保留以兼容测试与旧代码）。

**旧数据迁移**（一次性）：若 `app_skin` 不存在，且旧 `reading_theme` 为显式
`paper/parchment/night` 且 `theme` 不存在 → 写入 `theme = (night ? dark : light)`，
保持升级前整体亮暗观感。由 `core/theme/theme_migration.dart` 的
`migrateLegacyThemeSettings(SettingsRepository)` 完成，在 `ThemeController` 水合前调用。

**书库「切换主题」按钮**：语义改为切换**明暗**（light↔dark；system 时按当前有效亮度
取反并写入显式值）。页面配色为 `auto` 时页面随明暗联动（默认），显式选择则固定。

## 3. 皮肤 token

### 3.1 色板（浅 / 深）

| 角色 | A 纸本编辑 | B 石墨工具 | C 暖纸手账 |
|---|---|---|---|
| background | `#F4F0E8` / `#171513` | `#FAFAF8` / `#101112` | `#F7F3EC` / `#1C1915` |
| surface（面板） | `#EFEAE0` / `#1E1B17` | `#FFFFFF` / `#16171A` | `#F2EBDF` / `#27221C` |
| card | `#FBF8F1` / `#221F1A` | `#FFFFFF` / `#1B1C1F` | `#FFFFFF` / `#2B261E` |
| text | `#23201B` / `#EDE8DD` | `#1A1917` / `#E7E5E0` | `#2E2A24` / `#EFE9DE` |
| muted | `#8A8478` / `#A39B8B` | `#77766F` / `#8B8A86` | `#8A8175` / `#A29786` |
| accent | `#B23A2E` / `#D2604F` | `#B8791F` / `#E0A458` | `#C2673F` / `#D9805C` |
| onAccent | `#FFFFFF` / `#FFFFFF` | `#FFFFFF` / `#141312` | `#FFFFFF` / `#1B1713` |
| accentContainer | `#EBD3CE` / `#4A2823` | `#F3E3C9` / `#3B2C17` | `#F0DFD3` / `#3E2A1F` |
| onAccentContainer | `#3B1512` / `#F2D8D4` | `#3B2C17` / `#F3E3C9` | `#2E1A10` / `#F0DFD3` |
| secondary（C 的鼠尾草） | —（同 accent 家族） | —（同 accent 家族） | `#7C8C6E` / `#93A283` |
| outline / hairline | `rgba(35,32,27,.14)` / `rgba(237,232,221,.14)` | `rgba(0,0,0,.12)` / `rgba(255,255,255,.10)` | `rgba(46,42,36,.10)` / `rgba(239,233,222,.10)` |
| error | `#A23B30` / `#E07B70` | `#C2453B` / `#E0776E` | `#B34A34` / `#E0876F` |

`ColorScheme` 用 `ColorScheme.fromSeed(seedColor: accent, brightness)` 打底后 `copyWith`
上述关键角色（surface/onSurface/primary/primaryContainer/onPrimary/onPrimaryContainer/
secondary/secondaryContainer/error/surfaceContainerLow/Lowest/High/Highest/outline/
outlineVariant），保证 Material 组件有完整字段。

### 3.2 字体

- 新增字体族 **`ZhiYueSerif`**：从 `third_party/retainpdf/fonts/SourceHanSerifSC-Bold.otf`
  （SIL OFL 1.1）子集化（GB2312 6763 字 + ASCII + 常用标点/全角），产物放
  `assets/fonts/ZhiYueSerif-Bold.otf`（源字体为 Bold，主题中以 w700 使用），pubspec `fonts:` 声明。
  不新增运行时依赖；fonttools 仅作为生成工具（临时安装，不进入仓库依赖）。
- **A**：标题与展示字（`textTheme.displaySmall/headlineSmall/titleLarge` 以及书库页标题、
  页面大标题、对话框标题）用 `fontFamily: 'ZhiYueSerif'`，`fontWeight: FontWeight.w700`，
  字距 `+0.06em`（标题）/`+0.02em`（次级）；`titleMedium`/`titleSmall`
  （面板/对话框/设置节标题）也用宋体；正文系统无衬线。
- **B**：全部系统无衬线；数字/进度等启用 `FontFeature.tabularFigures()`；分组标签小号
  （10–11px）+ 大字距（`.14em`）。
- **C**：系统无衬线，标题较粗（w700），正文 13/14px。
- 缺字时由系统字体回退（Flutter 引擎自动 fallback）。

### 3.3 形状与层次

| | A | B | C |
|---|---|---|---|
| 圆角（小/中/面板） | 2 / 6 / 12 | 4 / 6 / 8 | 10 / 14 / 20 |
| 面板层次 | 细发丝边 + 极轻投影 | 1px 描边，无阴影 | 暖色柔和投影（`rgba(60,40,20,.10)`，blur 24，y 8） |
| 分隔线 | 1px hairline | 1px 描边 | 1px hairline |
| 卡片 | 裸封面 + 轻投影（`rgba(40,30,15,.12)`） | 扁平、描边 | 白卡 + padding 10 + 柔和阴影 |
| 按钮主样式 | 描边药丸 | 实心圆角 6 | 实心药丸 + 暖色投影 |

## 4. 结构变体（不只换色）

新增 `SkinSpec extends ThemeExtension<SkinSpec>`（挂在应用 ThemeData 上），字段：

```dart
enum SkinSearchStyle { underline, boxed, pill }
enum SkinFilterStyle { underlineTabs, pillChips }
enum SkinRailStyle { textDot, rowHighlight, pillHighlight }
enum SkinBookTileStyle { bareCover, flatBordered, card }
enum SkinButtonStyle { outlinePill, solidRounded, solidPill }

class SkinSpec extends ThemeExtension<SkinSpec> {
  final AppSkin skin;
  final Brightness brightness;
  final SkinSearchStyle searchStyle;
  final SkinFilterStyle filterStyle;
  final SkinRailStyle railStyle;
  final SkinBookTileStyle bookTileStyle;
  final SkinButtonStyle buttonStyle;
  final Color accent, onAccent, mutedText, hairline, cardColor;
  final double panelRadius, cardRadius, radiusMedium, radiusSmall;
  final List<BoxShadow> panelShadow, coverShadow;
  final bool serifTitles;
  // copyWith / lerp / == / hashCode
}
```

浮层的底色与描边不放进 `SkinSpec`：`appOverlayColor(context)`（`colorScheme.surfaceContainerLow`）
/ `appOverlayBorder(context)`（`outlineVariant` 的 60% 透明度）是唯一入口。

| 组件 | A | B | C |
|---|---|---|---|
| 书库侧栏（`category_rail`） | 文字 + 激活朱红点 | 图标+文字 + 行底色高亮 + 圆角 6 | 圆角药丸高亮（accentContainer 底） |
| 搜索框（书库/侧栏） | 下划线输入（无框，底部 1px） | 1px 描边方框 + 右侧 `⌘K` 提示 + 圆角 6 | 胶囊白底 + 细描边 |
| 筛选条（`library_filter_bar`） | 下划线页签（激活下划线 accent） | 下划线页签（激活下划线 accent） | 药丸 chips（激活实心 accent） |
| 书卡（`book_tile`） | 裸封面 + 投影、无外框 | 扁平封面 + 1px 描边、无投影 | 白色圆角卡（padding 10）+ 柔和阴影 |
| 导入按钮 | 描边药丸 | 实心圆角 6 | 实心药丸 |
| 标题栏（`app_title_bar`） | 纸色底 + 底部发丝线 | 石墨底 + 底部描边 | 奶油底（无底线） |

P2 起 `SkinSpec`/`SkinColors` 按值相等（阴影列表用 `listEquals`）；`SkinSpec.radiusSmall` 与
`SkinColors.radiusSmall` 同值（A 2 / B 4 / C 10），P2 组件统一通过 `spec.radiusSmall` 消费。

P1 组件读取方式：`final spec = Theme.of(context).extension<SkinSpec>()!;` 按字段分支。
所有颜色/字体/圆角优先走 `Theme.of(context)` 的 scheme / textTheme / component themes，
`SkinSpec` 只承载 Material ThemeData 表达不了的差异（结构款式、面板阴影、特定色）。

**P2 应用规则**（阅读器 + AI + 双语/搜索/截图）：

| 元素 | 规则 |
|---|---|
| 阅读器工具条 / 覆盖面板 / 侧栏 | 工具条底色 `surface`（与标题栏一致），A/B 底部 `spec.hairline`，C 无底线；侧栏底色 `surfaceContainerLow`，分隔线 `spec.hairline`；缩略图与页面占位圆角 `spec.radiusSmall`，标注条目/按钮圆角 `spec.radiusMedium` |
| 浮层（选区工具条、批注弹窗/输入框、AI 结果卡） | 底色/描边只走 `appOverlayColor` / `appOverlayBorder`；圆角 `spec.panelRadius`（工具条、结果卡）或 `spec.radiusMedium`（批注弹窗/输入框）；阴影 `spec.panelShadow`；不再引用 `Golden.radius*` / `Golden.panelShadow`，裸 `ThemeData` 回退字面量 18/13/8 与空阴影 |
| AI 气泡 / 输入框 / 结果卡 | 气泡圆角 `spec.radiusMedium`、气泡内图片 `spec.radiusSmall`；输入框边框交给 `inputDecorationTheme`（A 下划线 / B 方框 / C 胶囊）；结果卡标题按 `spec.serifTitles` 决定是否用 `ZhiYueSerif` |
| 对照栏 / 搜索 / 截图 / 引擎卡 | 对照栏与搜索页不新增结构枚举，颜色与输入样式随主题；截图预览卡圆角 `spec.radiusMedium`，遮罩与对比环固定语义色；引擎状态 chip 圆角 `spec.radiusMedium`，状态语义色固定 |
| 语义色 | 选区/高亮/低置信/截图遮罩/标注用户色固定，不随皮肤变化 |

## 5. 设置页与切换语义

`appearance_section.dart` 改为三行（均立即持久化、不参与草稿）：
1. **皮肤**：`SegmentedButton<AppSkin>`（三项：纸本编辑 / 石墨工具 / 暖纸手账，带小色板圆点）；
   描述「界面皮肤（配色、字体与组件风格）；阅读页配色在下方单独设置」。
2. **明暗**：`SegmentedButton<ThemeMode>`（浅色 / 深色 / 跟随系统，图标 sun / moon / sunMoon）；
   描述「界面明暗；页面配色为「跟随亮度」时页面也随之切换」。
3. **页面配色**：原「主题」一行改名，`ReadingTheme` 四段（自动 / 纸白 / 羊皮纸 / 暗夜）；
   描述「仅影响 PDF 页面渲染与夜读反色，不影响界面皮肤」。

`themeController` 目前无 UI 入口 → 本次补上。`skinControllerProvider` 新增于
`lib/core/theme/skin_controller.dart`（KV `app_skin`，默认 editorial，水合同 ThemeController）。

## 6. 实施分期

每阶段完成后门禁全绿（`flutter analyze` / `flutter test`），独立提交。

**P1 主题底座 + 书库 + 外壳**
- `AppSkin` 枚举 + `AppTheme.forSkin` + 三套 `SkinSpec`/色板/字体主题 + `SkinSpec` 扩展。
- `skin_controller.dart`、`theme_migration.dart`、`app.dart` 解析改造、`pubspec.yaml` 字体声明 + 字体子集文件。
- `appearance_section.dart` 三行；书库页（`library_page` 的标题/搜索/导入按钮）+
  `category_rail` + `library_filter_bar` + `book_tile` 皮肤化；`app_title_bar` 皮肤化。
- 书库「切换主题」语义改为明暗切换。
- 测试：默认皮肤/持久化、迁移、`forSkin` token 断言、切换语义、三套变体组件渲染。

**P2 阅读器 + AI**
- `reader_toolbar`、`sidebars/*`（目录/缩略图/标注）、`overlay_panel`、`floating_toolbar`、
  `note_composer`/`note_popup`/`note_composer`、`selection_layer` 手柄与选区色、`hit_highlight_layer`。
- AI：`ai_panel_side`、`result_card`、`message_bubble`、`ai_composer_field`、`ai_thread_tile`、`ai_conversations_page`。
- 对照视图 `bilingual/*`（`translated_pane`、设置段）、`screenshot/free_screenshot_overlay`、`search_page`。
- 测试：阅读器/面板在默认皮肤下冒烟 + 三套主题下关键文字/按钮可寻。

**P3 设置/对话/对话框与收尾**
- `settings_widgets`（SettingsSection 等）、`confirm_dialog`、`text_input_dialog`、`app_overlay`、
  `category_*_dialog`、`export`/`note` 对话框；空态/加载态；hover/press 动效与焦点环。
- 三套皮肤 × 浅/深 截图（Xvfb 真机截图或 widget golden）与手动验收清单。
- 文档：PRODUCT（外观设置）、README、THIRD_PARTY（字体子集）。
- 测试：全量 330 + 新增；修改 `settings_reading_theme_test` 中因切换语义变化而失效的断言。

**P3 状态（2026-12-26）**：已完成。三套皮肤 × 浅/深的书库与设置页截图按仓库约定
仅本地生成（`build/screenshots/`，不入库），可复现截图 harness 与手动验收清单见
[`docs/design/skins/README.md`](../../design/skins/README.md)。
最终门禁：`flutter analyze` 0 issues、`flutter test` 496 通过、`cargo test` 160 通过 / 12 忽略。

## 7. 测试计划

新增 `test/skin_theme_test.dart`：
1. 默认皮肤 = editorial；`set` 持久化（FakeSettings writes['app_skin']）。
2. 迁移：旧库（reading_theme=night, 无 theme/app_skin）→ 写入 theme=dark；paper/parchment → light；auto 或已有 theme 不动。
3. `AppTheme.forSkin`：三套 × 浅/深 的 `colorScheme.surface` / `primary` 等于规范色；
   A 的 `textTheme.displaySmall.fontFamily == 'ZhiYueSerif'`，B/C 不是；`SkinSpec` 结构变体字段符合表。
4. 书库「切换主题」：light→dark→light；system 时按有效亮度取反并写入显式值。
5. 组件变体：搜索框/筛选条/书卡/侧栏在 A/B/C 下渲染对应款式（按 Key/类型断言，如 A 搜索框无 OutlineInputBorder）。
6. 页面配色独立：改 `reading_theme` 不影响 `colorScheme.surface`；`ReadingPalette` 扩展仍按页面配色生效。
更新 `test/settings_reading_theme_test.dart` 语义相关断言。

## 8. 验收标准

- 三套皮肤 × 浅/深 都可切换且即时生效、重启保持；默认 A。
- 书库/阅读器/AI/设置/对话框全部随皮肤变化，切换后无残留旧色/旧圆角。
- 阅读页面配色独立：任选皮肤 + 任一页面配色组合正常；夜读反色仍有效。
- 明暗切换按钮语义正确；旧用户升级观感不变。
- 字体：A 的标题使用内置宋体；缺字正常回退；安装包增重 ≤ 5MB。
- 全量门禁（analyze / flutter test / cargo test 不回归）；AI 配置读回回归。
- 三套皮肤 × 浅/深 截图与手动验收清单交付。

## 9. 风险与备注

- 字体子集生成需 fonttools：实施时临时安装到 build/ 下（不入仓库依赖）；OFL 许可登记 THIRD_PARTY。
- 现有测试中依赖旧主题语义的断言（`settings_reading_theme_test`、书库切换按钮、可能的颜色断言）
  需按新语义最小修改；其余测试不得放宽。
- 视觉差异来自 `SkinSpec` 结构变体；P1 仅落地书库/外壳，其他屏在 P2/P3 前仍使用旧样式但
  配色/字体已随主题变化（中间态可接受）。
- 主题切换动画：显式不做跨皮肤过渡动画（避免闪烁与复杂度），切换即重建。
