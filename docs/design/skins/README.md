# 应用皮肤截图与手动验收

三套皮肤 —— **A 纸本编辑（默认）**、**B 石墨工具**、**C 暖纸手账** —— 各提供浅色 / 深色
两套界面。本目录保存 12 张可复现的验收截图和手动验收清单；设计规格见
[`docs/superpowers/specs/2026-12-25-app-skins-design.md`](../../superpowers/specs/2026-12-25-app-skins-design.md)。

截图由 [`scripts/visual/skin_screenshots_test.dart`](../../../scripts/visual/skin_screenshots_test.dart)
在 Flutter widget test 中渲染，不是真机抓屏。它覆盖**书库**与**设置**两个页面；阅读器、
批注、AI、双语、搜索、截图与对话框按下方清单在真机上手动验收。

## 截图清单

| 页面 | 皮肤 | 浅色 | 深色 |
|---|---|---|---|
| 书库 `LibraryPage` | A 纸本编辑 | [library-editorial-light.png](library-editorial-light.png) | [library-editorial-dark.png](library-editorial-dark.png) |
| 书库 `LibraryPage` | B 石墨工具 | [library-graphite-light.png](library-graphite-light.png) | [library-graphite-dark.png](library-graphite-dark.png) |
| 书库 `LibraryPage` | C 暖纸手账 | [library-warm-light.png](library-warm-light.png) | [library-warm-dark.png](library-warm-dark.png) |
| 设置 `SettingsPage` | A 纸本编辑 | [settings-editorial-light.png](settings-editorial-light.png) | [settings-editorial-dark.png](settings-editorial-dark.png) |
| 设置 `SettingsPage` | B 石墨工具 | [settings-graphite-light.png](settings-graphite-light.png) | [settings-graphite-dark.png](settings-graphite-dark.png) |
| 设置 `SettingsPage` | C 暖纸手账 | [settings-warm-light.png](settings-warm-light.png) | [settings-warm-dark.png](settings-warm-dark.png) |

覆盖内容：

- **书库**（1440×900）：4 本假书与 `scripts/visual/covers/` 的渐变封面、左侧导航栏
  （截图停在「导航」页签；文件夹 / 标签页签见手动验收）、筛选条（全部格式 / PDF / 图片）、
  书卡（A/B/C 三款）、导入按钮、右上角主题与设置按钮。书卡数据来自
  `LibraryBooksNotifier` 的测试子类，分类与阅读进度用内存假数据替换，不访问 Rust 核心。
- **设置**（1100×1400）：外观三行（皮肤 / 明暗 / 页面配色）、阅读器、AI 设置、
  服务与模型（API 协议、Base URL、模型能力 chip）、视觉配置。AI 与翻译仓库使用
  `test/helpers/` 的 `FakeAiRepo` / `FakeSettings` / `FakeTranslationRepo`；
  设置页 560 / 700 / 900 / 1400 宽度的无溢出由 `test/settings_layout_test.dart` 持续覆盖。

## 重现

```bash
scripts/render_skin_screenshots.sh
```

- 脚本定位 Flutter SDK、Noto Sans SC、Lucide 与 MaterialIcons 字体，运行
  `flutter test --no-pub scripts/visual/skin_screenshots_test.dart`，先输出到
  `build/screenshots/`，再把 12 张 PNG 复制到本目录。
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

- [ ] **设置 → 外观**：三套皮肤切换即时生效；浅色 / 深色 / 跟随系统；页面配色（跟随亮度 /
  纸白 / 羊皮纸 / 暗夜）四档互不影响；重启后保持；书库快捷切换只改明暗。
  路径：设置 → 外观；书库右上角主题按钮。
- [ ] **书库**：标题在 A 为宋体、B/C 为无衬线；侧栏（导航 / 文件夹 / 标签）三种激活样式；
  筛选条三种款式；书卡三种款式；导入按钮三种形状。
  路径：书库 → 左侧三个页签 / 筛选条 / 四本书卡 / 右下角导入。
- [ ] **阅读器**：工具条底线 A/B 有、C 无；侧栏圆角随皮肤；目录 / 缩略图 / 标注面板可用；
  工具条数字在 B 为等宽数字（tabular）。
  路径：打开任意 PDF → 阅读器工具条与三个侧栏。
- [ ] **批注**：选区色随 accent；浮动工具条 / 批注弹窗 / 输入卡圆角随皮肤；批注色板保持。
  路径：阅读器中选中文本 → 高亮 / 批注。
- [ ] **AI**：侧栏面板、结果卡圆角与阴影、消息气泡圆角；输入框 A 下划线 / B 方框 / C 胶囊。
  路径：阅读器或书库 → AI 侧栏 → 提问 / 截图提问。
- [ ] **双语 / 搜索 / 截图**：对照面板与搜索页无旧色 / 旧圆角；截图遮罩的语义色不变。
  路径：阅读器 → 对照阅读 / 全文搜索 / 自由截图。
- [ ] **对话框**：确认、文本输入、分类选择 sheet 的圆角 / 阴影 / 标题（A 宋体）/ 按钮形状。
  路径：书库删除书籍、新建文件夹、移动书籍；阅读器内确认类弹窗。
- [ ] **设置组件**：`SettingsSection` 圆角 / 阴影 / 描边；输入框随皮肤；模板 chip 的 hover / 焦点。
  路径：设置 → 外观 / AI 设置 → 模板 chip。
- [ ] **空态 / 加载态**：标题与 spinner 使用当前主题色。
  路径：清空书库后的空态；冷启动 / 异步加载时。
- [ ] **键盘**：Tab 焦点环可见；Esc / Enter 行为不回归。
  路径：任意对话框内 Tab 遍历、Esc 关闭；输入框内 Enter 确认。
- [ ] **主题切换动画**不出现跨皮肤渐变；缺字回退正常（A 标题生僻字 / emoji）。
  路径：连续切换三套皮肤与明暗；在 A 皮肤查看含生僻字的书名 / 章节。
- [ ] **包体增重 ≤ 5MB**；`Noto Sans SC` 与截图工具未额外打进安装包（Lucide / MaterialIcons
  由应用现有依赖正常提供）。路径：对比构建产物 / 查看 `docs/THIRD_PARTY.md`。

## 最近一次门禁（2026-12-26）

- 截图 harness：`flutter test --no-pub scripts/visual/skin_screenshots_test.dart` → 2 tests passed，
  生成 12 张 PNG。
- 全量：`flutter analyze --no-pub` → 0 issues；`flutter test --no-pub` → 496 passed；
  `cargo test --manifest-path rust/Cargo.toml --locked` → 160 passed / 12 ignored。
