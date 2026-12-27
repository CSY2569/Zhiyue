# 应用皮肤截图与手动验收

四套皮肤 —— **A 纸本编辑（默认）**、**B 石墨工具**、**C 暖纸手账**、**D 透蓝** —— 各提供浅色 / 深色
两套界面。前三套共用同一套页面骨架、组件结构、圆角与阴影，仅在色板、标题字体、数字
字形（B 使用等宽表格数字）与强调色上区分（A/B 为雾蓝 Mist，C 保留暖色强调）。D 透蓝是
玻璃优先皮肤：冷色光晕画布、半透明磨砂壳层与卡片、文楷标题（ZhiYueKai）、独立圆角，
并提供「玻璃效果」开关；书页与长文本保持不透明。本目录保存手动验收清单与截图生成说明；
16 张验收截图按仓库约定
（[README「仓库约定」](../../../README.md#仓库约定)：截图永不提交）只保留在本地
`build/screenshots/`，不进入版本库。设计规格见
[`2026-12-26-ui-unification-design.md`](../../superpowers/specs/2026-12-26-ui-unification-design.md)
（当前骨架 / 强调色）与
[`2026-12-25-app-skins-design.md`](../../superpowers/specs/2026-12-25-app-skins-design.md)
（配色、字体、迁移与子集；标题栏 / 骨架部分已由前者替代）。

截图由 [`scripts/visual/skin_screenshots_test.dart`](../../../scripts/visual/skin_screenshots_test.dart)
在 Flutter widget test 中渲染，不是真机抓屏。它覆盖**书库**与**设置**两个页面；阅读器、
批注、AI、双语、搜索、截图与对话框按下方清单在真机上手动验收。

## 截图清单

| 页面 | 皮肤 | 浅色（`build/screenshots/`） | 深色（`build/screenshots/`） |
|---|---|---|---|
| 书库 `LibraryPage` | A 纸本编辑 | `library-editorial-light.png` | `library-editorial-dark.png` |
| 书库 `LibraryPage` | B 石墨工具 | `library-graphite-light.png` | `library-graphite-dark.png` |
| 书库 `LibraryPage` | C 暖纸手账 | `library-warm-light.png` | `library-warm-dark.png` |
| 设置 `SettingsPage` | A 纸本编辑 | `settings-editorial-light.png` | `settings-editorial-dark.png` |
| 设置 `SettingsPage` | B 石墨工具 | `settings-graphite-light.png` | `settings-graphite-dark.png` |
| 设置 `SettingsPage` | C 暖纸手账 | `settings-warm-light.png` | `settings-warm-dark.png` |
| 书库 `LibraryPage` | D 透蓝 | `library-glass-light.png` | `library-glass-dark.png` |
| 设置 `SettingsPage` | D 透蓝 | `settings-glass-light.png` | `settings-glass-dark.png` |

覆盖内容：

- **书库**（1440×900）：4 本假书与 `scripts/visual/covers/` 的渐变封面、停靠在左侧的 208px
  分类栏（顶部「导航 / 文件夹 / 标签」分段切换，截图停在「导航」页签；文件夹 / 标签页签见
  手动验收）、分类栏底部固定的「设置 / 明暗」工具区、四按钮首页标题行（「我的书库」+
  书库 / AI 对话 / 全文搜索，当前书库图标为选中态）、书名搜索框 + 「全部格式 / PDF / 图片」
  分段筛选、统一的卡片式书卡、右下角「导入」悬浮按钮；不再有旧的圆角双面板外框。书卡数据来自
  `LibraryBooksNotifier` 的测试子类，分类与阅读进度用内存假数据替换，不访问 Rust 核心。
  D 透蓝的书库在根部铺 `AppBackdrop` 光晕，侧栏是内嵌的玻璃面板，书卡使用卡片玻璃层。
- **设置**（1100×1400）：内容区最大宽度 860 居中，页面内自带标题页头（设置不显示当前页
  图标，无 AppBar 或重复返回箭头）；外观行（皮肤 / 明暗 / 页面配色，透蓝额外显示「玻璃效果」）、
  阅读器、AI 设置、服务与模型（API 协议、Base URL、模型能力 chip）、视觉配置。AI 与翻译仓库使用
  `test/helpers/` 的 `FakeAiRepo` / `FakeSettings` / `FakeTranslationRepo`；
  设置页 560 / 700 / 900 / 1400 宽度的无溢出由 `test/settings_layout_test.dart` 持续覆盖。

## 重现

```bash
scripts/render_skin_screenshots.sh
```

- 脚本定位 Flutter SDK、Noto Sans SC、Lucide 与 MaterialIcons 字体，运行
  `flutter test --no-pub scripts/visual/skin_screenshots_test.dart`，输出到
  `build/screenshots/`（本目录只保留清单，不复制 PNG——截图永不提交）。
- 字体路径可用环境变量覆盖：`ZHIYUE_SANS_FONT`（Noto Sans SC）、
  `ZHIYUE_LUCIDE_FONT`、`ZHIYUE_MATERIAL_FONT`；`ZHIYUE_NOTO_TTC` 可指定提取源
  （默认 `/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc`）。脚本会打印实际使用的路径。
- 缺 `build/NotoSansSC-Regular.otf` 时，脚本用 fontTools 从系统 TTC 抽取 SC face；
  本机没有 fontTools 时会给出明确错误。Noto Sans SC 仅用于截图（应用运行时使用系统
  无衬线字体），不在安装包里；Lucide / MaterialIcons 来自应用与 Flutter SDK 的既有资源，
  脚本只是从本机读取，不会新增打包内容。
- `scripts/` 不在 `flutter test` 的默认收集范围内，截图 harness 不会拖慢或污染全量测试。
- 截图里的正文字体用 Noto Sans SC 代替运行时的平台无衬线字体，图标使用从 pub cache / SDK
  加载的 Lucide 与 MaterialIcons；因此字宽与真机可能有细微差异。`ZhiYueSerif` 是应用随包的
  宋体子集，A 皮肤标题在截图里就是真实字体。

## 手动验收清单

逐项在真机 / 桌面应用上勾选；「路径」给出最短操作入口。

- [ ] **设置 → 外观**：四套皮肤切换即时生效；浅色 / 深色 / 跟随系统；页面配色（跟随亮度 /
  纸白 / 羊皮纸 / 暗夜）四档互不影响；重启后保持；书库底部「明暗」按钮只改明暗。
- [ ] **透蓝玻璃**：选中「透蓝」后显示「玻璃效果」开关；浅/深色下书库、阅读器工具条与侧栏、
  设置分区、AI/搜索/批注入口均为玻璃外观；关闭开关后无实时背景模糊（近实色磨砂）；PDF
  页面、封面与长正文保持不透明；标题使用文楷；窄屏四段皮肤选择器为两行不溢出。
  路径：设置 → 外观；书库分类栏底部「明暗」。
  - 平板桌面式 UI 扩展：宽度 ≥700dp 的触屏平板，其阅读器标题栏/工具栏、阅读器
    悬浮侧栏与书库悬浮分类栏也使用玻璃壳层与实时模糊；手机和桌面不变。设计见
    `docs/superpowers/specs/2026-12-27-tablet-desktop-floating-ui-design.md`。
- [ ] **书库骨架**：左侧停靠 208px 分类栏（紧凑宽度下改为抽屉）+ 右侧内容区，无旧圆角双面板
  外框；分类栏「导航 / 文件夹 / 标签」分段切换与当前项左指示条；底部固定「设置」「明暗」两个
  等宽按钮（18px 图标）；四按钮首页标题行（「我的书库」+ 书库 / AI 对话 / 全文搜索，当前
  书库图标选中）；搜索框 + 「全部格式 / PDF / 图片」分段筛选；统一卡片式书卡；右下角「导入」。
  路径：书库 → 标题行 / 分类栏与底部按钮 / 筛选条 / 书卡 / 右下角导入。
- [ ] **强调色与标题字体**：A/B 选中态、主按钮、焦点与链接为雾蓝 Mist，C 保留暖色强调；A 的
  页面标题与首页「我的书库」使用宋体，B/C 使用系统无衬线；B 的数字为等宽（tabular）；C 的
  暖色色板与阅读配色不变。
  路径：书库 / 二级页 / 设置页逐套切换皮肤，对比标题、选中项与主按钮。
- [ ] **二级页页头**：AI 对话只显示当前 sparkles 图标、全文搜索只显示当前放大镜图标、设置
  不显示图标；页面内大标题（24px）+ 小号副标题；窗口栏居中「智阅」并显示返回按钮，不重复
  页面标题。
  路径：书库 → 标题行 AI / 搜索图标或分类栏底部设置 → 查看页头与窗口栏。
- [ ] **输入框与控件尺寸**：输入框 / 搜索框高 36，搜索页主搜索框 40，AI 输入框单行高 38
  （Shift+Enter 多行时自然增高）；分段控件高 36；导航 / 标题按钮 36 高、10 圆角、20px 图标；
  主操作按钮为药丸形（AI 结果卡发送为 38 高药丸形 FilledButton）。
  路径：书库搜索与筛选、全文搜索页、AI 对话输入框。
- [ ] **阅读器**：无书库 / 全局侧栏；窗口栏显示返回与当前书名；窗口栏下方只有统一的阅读器
  工具条（三套皮肤同一结构）；桌面 / 平板的目录、缩略图、标注与 AI 停靠面板使用统一面板
  外观（AppPanel：16px 圆角、细边、panelShadow，外圈 8px 留白）且仍可拖拽调整宽度；窄屏
  全屏面板保持原布局；工具条数字在 B 为等宽数字（tabular）。
  路径：打开任意 PDF → 窗口栏、阅读器工具条与三个侧栏 / AI 面板。
- [ ] **批注**：选区色随当前皮肤强调色（A/B 雾蓝、C 暖色）；浮动工具条 / 批注弹窗 / 输入卡
  使用统一面板外观（16px 圆角、统一阴影与描边）；批注色板保持。
  路径：阅读器中选中文本 → 高亮 / 批注。
- [ ] **AI**：侧栏面板、结果卡与消息气泡使用统一面板外观；输入框单行高 38（多行自然增高）、
  与其余控件同一结构（不再有下划线 / 方框 / 胶囊的皮肤差异）；结果卡发送为 38 高药丸形主
  按钮，侧栏输入框保持 Enter 发送（无发送按钮）。
  路径：阅读器或书库 → AI 侧栏 → 提问 / 截图提问。
- [ ] **双语 / 搜索 / 截图**：对照面板与搜索页使用统一面板外观与当前强调色；搜索页主搜索框
  高 40；截图遮罩的语义色不变。
  路径：阅读器 → 对照阅读 / 全文搜索 / 自由截图。
- [ ] **对话框**：确认、文本输入、分类选择 sheet 使用统一圆角 / 阴影 / 描边与当前强调色；
  标题字体 A 宋体、B/C 无衬线；按钮形状统一。
  路径：书库删除书籍、新建文件夹、移动书籍；阅读器内确认类弹窗。
- [ ] **设置组件**：`SettingsSection` 卡片圆角 / 阴影 / 描边统一；输入框统一 36 高；模板 chip
  的 hover / 焦点；设置页页头只有标题 / 副标题、不显示当前页图标，无 AppBar 或重复返回箭头；
  内容列最大宽度 860 居中。
  路径：设置 → 外观 / AI 设置 → 模板 chip。
- [ ] **紧凑窗口栏**：窄窗下书库窗口栏显示菜单入口，点击打开含分类栏与底部「设置 / 明暗」的
  抽屉；抽屉内分类、筛选与设置 / 明暗行为与桌面分类栏一致。
  路径：缩窄窗口 → 窗口栏菜单 → 抽屉。
- [ ] **空态 / 加载态**：标题与 spinner 使用当前主题色。
  路径：清空书库后的空态；冷启动 / 异步加载时。
- [ ] **键盘**：Tab 焦点环可见；Esc / Enter 行为不回归。
  路径：任意对话框内 Tab 遍历、Esc 关闭；输入框内 Enter 确认。
- [ ] **主题切换动画**不出现跨皮肤渐变；缺字回退正常（A 标题生僻字 / emoji）。
  路径：连续切换四套皮肤与明暗；在 A 皮肤查看含生僻字的书名 / 章节。
- [ ] **包体增重 ≤ 5MB**；`Noto Sans SC` 与截图工具未额外打进安装包（Lucide / MaterialIcons
  由应用现有依赖正常提供）。路径：对比构建产物 / 查看 `docs/THIRD_PARTY.md`。

## 最近一次门禁（2026-12-26）

- 截图 harness：`flutter test --no-pub scripts/visual/skin_screenshots_test.dart` → 2 tests passed，
  生成 16 张 PNG（含透蓝浅/深的书库与设置）。
- 全量：`flutter analyze --no-pub` → 0 issues；`main` 全量 Flutter 701 项通过；
  `android` 全量 Flutter 720 项通过（透蓝交付 2026-12-27）。
- Rust：本轮（最终复核修复轮）未改动 Rust，未重新运行 `cargo test`；此前记录为
  `cargo test --manifest-path rust/Cargo.toml --locked` → 160 passed / 12 ignored。
