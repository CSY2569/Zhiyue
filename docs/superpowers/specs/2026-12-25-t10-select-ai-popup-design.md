# T10 · 划词即弹 AI — 设计规格

> 日期：2026-12-25 · 分支：main · 状态：设计已批准，待实施
> 来源：docs/ROADMAP.md §3 T10（P2 · S）；执行策略：五项 UI 任务串行独立循环的第一项。

## 1. 背景与目标

**现状**：选中文字后弹出标记工具条（翻译/解释/搜索/复制/高亮/下划线/删除线/笔记），
触发 AI 需在工具条上再点一次（`floating_toolbar.dart:238-245` → `_aiAction:288`）。

**目标**：选区确认后延迟 300ms 自动弹出紧凑快捷卡片（翻译/解释），一键直达 AI；
默认关闭、设置可开；不干扰拖拽、长按、标记等既有操作。

**非目标**：
- 不改工具条现有按钮、布局与拖拽行为。
- 不新做结果展示界面（完整结果由现有 AI 结果卡片承接）。
- 不动 Android 分支（ROADMAP 决策 Q5：触摸端逻辑后续单独一轮）。
- 不改动 `AiConfig` JSON（开关走独立键值存储）。
- 不引入新依赖。

## 2. 现状证据

| 事实 | 位置 |
|---|---|
| 选区确认入口（两处，持有图层原点 + 行矩形） | `selection_layer.dart:344`、`:513`（`commitSelection(sel, 首行全局矩形)`） |
| 选区状态：selection / toolbarAnchor / toolbarPos / noteTargetId / composerPos | `selection_provider.dart:11-58` |
| 拖拽中 anchor 为 null（工具条隐藏）；确认时 anchor 非 null | `selection_provider.dart:65-78` |
| AI 动作现有路径：`startAction(action, sel.text, bookId, bookTitle)` → 清选区 | `floating_toolbar.dart:288-295` |
| 独立 KV 开关先例（立即持久化、不进 AiConfig） | `outline_settings.dart`（outlineExpandAllProvider）+ `reader_section.dart:30-35` |
| 工具条自动定位在选区上方 | `selection_provider.dart:24-26` 注释 |
| 触摸平台判定 | `PlatformHost.current.touch` |

## 3. 设计

### 3.1 设置开关

- 新 provider `selectAiPopupEnabledProvider`（Notifier<bool>），KV 键 `select_ai_popup`，
  默认 `false`；`set(v)` 立即持久化（loadSetting/persistSetting，与 outlineExpandAll 同构）。
- 设置页「阅读器」分区新增 `SettingsSwitchRow`：
  - 标题：划词即弹 AI
  - 描述：选中文字后短暂延迟弹出翻译/解释快捷卡片；关闭则仅显示标记工具条
- 文件：新建 `lib/features/reader/providers/select_ai_popup_settings.dart`
  （与 outline_settings.dart 同级同构）；`reader_section.dart` 加一行。

### 3.2 选区状态扩展

- `SelectionUiState` 增加 `aiPopupAnchor`（`Rect?`）：选区**最后一行**的全局矩形。
- `commitSelection(sel, anchor, {Rect? belowAnchor})` 增加可选参数；两处调用点用
  `sel.lineRects.last` 以同一原点/尺寸换算传入；`clearAnchor` 时一并清除。
- `copyWith` 增加 `aiPopupAnchor` / `clearAiPopupAnchor`。

### 3.3 弹出时机（独立状态管理）

新 `selectAiPopupProvider`（Notifier<SelectAiPopupState>，State = `{bool visible, Rect? anchor}`）：

- `ref.listen` 选区的 `(selection, toolbarAnchor, aiPopupAnchor, noteTargetId, composerPos)` 与开关：
  - 开关开 && 非触摸平台 && selection != null && toolbarAnchor != null（已确认）&& 无笔记/便签
    → 启动 300ms Timer，到时 `visible = true, anchor = aiPopupAnchor`。
  - 任一条件破坏（拖拽中 anchor 为 null / 选区清除 / 笔记或便签打开 / 开关关）→ 取消 Timer、`visible = false`。
- 重复确认（选区变化后重新 commit）：重置计时。
- `dismiss()`：隐藏卡片并记录当前选区对象（`_dismissedFor`）；同一选区对象不再自动弹出，
  选区清除或重新确认（新对象）时复位。
- `ref.onDispose` 取消 Timer。
- 触摸平台（`PlatformHost.current.touch`）恒不触发。

### 3.4 卡片组件

新 `SelectionAiPopup`（ConsumerWidget，`lib/features/annotation/widgets/selection_ai_popup.dart`）：

- 只 watch `selectAiPopupProvider`；不可见时 `SizedBox.shrink`。
- 定位：锚点下方 8px；水平居中于锚点并 clamp 进视口（左右留 12px）；
  **不遮挡工具条优先于翻转**（终审修正）：工具条默认在选区上方、贴顶时会翻到选区下方；卡片只在
  「工具条能在上方安放（按工具条的**首行锚点** + **实测高度**判断，未测得时回退 56dp）」且
  「卡片下方放得下（保守 56dp）」时显示，
  否则隐藏让位（工具条自带翻译/解释按钮，功能不缺失）。布局用 `CustomSingleChildLayout`（与工具条同模式）。
  卡片面板样式与工具条/结果卡片一致（appOverlayColor + 发丝边框 + 18dp 圆角）。
- 外观：紧凑单行卡片，「翻译」「解释」按钮 + 关闭（×）；与工具条同一面板语言
  （appOverlayColor + 发丝边框 + Golden.radiusPanel，无阴影）。
- 行为：
  - 翻译/解释 → `aiProvider.notifier.startAction(action, sel.text, bookId, bookTitle)` →
    `selectionProvider.notifier.clear()`（与 `_aiAction` 逐字同路径）；选区清除后卡片自动消失，
    现有结果卡片（cardVisible）承接完整结果。
  - 关闭 → 仅隐藏卡片（不清选区，工具条仍在）：popup notifier 提供 `dismiss()`，
    本次选区生命周期内不再自动弹出（直到选区清除或重新确认）。
- 挂载：`reader_page.dart` 的 overlay 层，与 FloatingToolbar 同级（Stack 内追加）。

### 3.5 数据流

```
拖拽结束/长按 → selection_layer.commitSelection(sel, 首行矩形, belowAnchor: 末行矩形)
  → selectionProvider 更新 → selectAiPopupProvider 监听命中 → 300ms Timer
  → visible=true → SelectionAiPopup 渲染（锚点下方）
  → 点「翻译」→ startAction + clear → 卡片消失 + 结果卡片显示
```

## 4. 边界与错误处理

| 场景 | 行为 |
|---|---|
| 拖拽进行中（anchor null） | 不计时、不显示 |
| 300ms 内选区清除/改变 | 取消计时；改变后重新确认则重新计时 |
| 笔记/便签打开 | 隐藏卡片并取消计时（避免浮层打架） |
| AI 动作发起后 | 选区清除 → 卡片自动消失 |
| 开关运行中被关闭 | 立即隐藏 |
| 视口边缘 | 贴顶/贴底时让位隐藏（不遮挡工具条）；中部 clamp 进视口 |
| 触摸平台 | 恒不触发（Q5） |
| 页面销毁 | Timer 随 onDispose 取消 |
| startAction 失败 | 沿用现有错误路径（结果卡片显示错误），卡片不额外处理 |

## 5. 测试计划

Widget 测试（新文件 `test/select_ai_popup_test.dart`，fake 仓库沿用现有 harness）：
1. 默认关：确认选区 + pump 300ms → 无卡片。
2. 开启：确认选区 → pump 299ms 无 → pump 至 300ms 出现。
3. 拖拽中（updateSelection，anchor null）不出现；重新确认后计时重启。
4. 清除选区 → 卡片消失、计时取消。
5. 点「翻译」→ fake ai repo 收到 translate 动作 + 选区被清除。
6. 打开便签 → 卡片隐藏。
7. 关闭按钮 → 卡片隐藏但选区保留；同一选区不再自动弹。
8. 开关持久化：set 后 KV 写入（fake settings repo 断言）。
9. 触摸平台模拟（PlatformHost.touch=true 的 harness 变体，若现有 harness 不支持则标注为手动验收项）。

Rust：无改动。门禁：`cargo test` / `flutter analyze` / `flutter test` 全绿 +
`ai_config` 原样读回回归（虽未触碰，按 ROADMAP §7 执行）。

## 6. 验收标准

**自动化**：上述测试通过；全量门禁零失败。

**手动验收清单**（实机勾选）：
- [ ] 设置「阅读器」分区出现「划词即弹 AI」开关，默认关；拨动后重启应用保持。
- [ ] 关闭时划词行为与旧版完全一致（仅工具条）。
- [ ] 开启后划词确认约 300ms 弹出卡片，位于选区下方，不遮挡工具条。
- [ ] 点「翻译」/「解释」→ 结果卡片出现且内容正确；卡片消失。
- [ ] 点 × → 卡片消失，工具条与选区仍在。
- [ ] 拖拽调整选区过程中卡片不闪现；重新确认后重新弹出。
- [ ] 打开笔记/便签时卡片让位。
- [ ] 屏幕边缘选区（贴顶/贴底）：卡片让位隐藏，工具条不被遮挡；中部选区卡片显示在下方。
- [ ] AI 配置回归：设置页保存后 ai_config 原样读回（字段不丢）。

## 7. 提交

独立提交：`feat(reader): optional select-to-AI popup (ROADMAP T10)`，
正文写明为什么（减少一次点击）与默认关的取舍。
