# 智阅（ZhiYue）

原生 AI 集成的本地阅读器：阅读 PDF（文字版 / 扫描版）与图片文件，选中文字即可翻译、解释、搜索；支持文本层与图像层标记；内置完全离线的本地 OCR 与多模态识图。

> **当前阶段：M0–M7 全部核心功能已完成。** 书库管理、PDF 管线、选区与文本层标记、AI 对话与识图、整页 OCR 与图像层标记、全文搜索、对照阅读（双语翻译）均已实现，另有 OCR 精度增强（7.1.x 系列）与占用优化（2026-12，见下文「性能与占用」）。详见 [`docs/PRODUCT.md`](docs/PRODUCT.md)（功能现状）。
>
> 本分支（`main`）已将对照阅读的翻译引擎整体替换为**内置的 RetainPDF 管线**
> （MIT，随包分发，Typst 重排；登记见 [`docs/THIRD_PARTY.md`](docs/THIRD_PARTY.md) §2，
> RetainPDF 引擎的替换经过见 git log（2026-10 的翻译引擎系列提交）。

## 架构

```
┌────────────────────────────────────────────────┐
│ Flutter Desktop（UI 层，Dart）                  │
│  书库  阅读区  标记层  侧边栏  AI 面板  设置      │
│  状态管理：Riverpod   路由：go_router           │
└───────────────────┬────────────────────────────┘
                    │ flutter_rust_bridge v2（类型安全 FFI）
┌───────────────────┴────────────────────────────┐
│ Rust 核心层（无 UI，全部重活）                    │
│  PDF（pdfium-render）  OCR（rapidocr-core）      │
│  AI（reqwest SSE 流式）SQLite + FTS5 + jieba    │
│  数据模型 / 命令接口（FRB 导出）                 │
└────────────────────────────────────────────────┘
```

- **分工原则**：所有重活与数据在 Rust 侧（PDF 渲染、OCR、AI 网络、数据库、搜索索引）；Flutter 只做绘制与交互。
- **完全离线 OCR**：rapidocr-core（PP-OCRv4 det/cls/rec，ONNX Runtime 静态链接），高精度 + 快速双模式，模型随安装包内置（~210MB）。引擎懒加载、**单活动模式**（两套模型不叠加常驻），离开阅读器 / 系统内存压力时释放，下次扫描按需重载。
- **AI 侧**：OpenAI 兼容协议（BYOK，可配 DeepSeek / Kimi / 通义等），流式对话 + 自由截图多模态识图。历史**懒加载 + 有界驻留**（最多 3 个窗口的消息在内存）；流式期间纯文本渲染，完成后一次性渲染 Markdown + LaTeX。
- **占用控制**：页面位图按字节预算驱逐（移动 96MB / 桌面 192MB），译文页 64MB、全局 ImageCache 32MB；离开阅读器即释放全部解码缓存与 Rust 文档句柄；重活一律 `spawn_blocking`，不饿死异步流。审查与实施记录见 [`OPTIMIZATION_REPORT.md`](OPTIMIZATION_REPORT.md)。
- **四套界面皮肤**：纸本编辑 / 石墨工具 / 暖纸手账 / 透蓝（设置 → 外观），默认纸本编辑；前三套共用同一套页面骨架、组件结构、圆角与阴影，只在色板、标题字体（纸本编辑宋体，其余系统无衬线）、数字字形（石墨工具使用等宽表格数字）与强调色上区分。透蓝是玻璃优先皮肤：冷白光晕画布、半透明磨砂壳层与卡片、文楷标题（ZhiYueKai）和更大圆角；书页、封面与长文本始终不透明，外观里提供「玻璃效果」开关。阅读页配色（纸白/羊皮纸/暗夜）仍独立设置。书库、阅读器工具条与侧栏、批注浮层、AI 面板/结果卡、双语对照、搜索与截图界面均应用同一套组件结构并随皮肤切换配色。四套皮肤 × 浅/深截图的生成方式与手动验收清单见 [`docs/design/skins/README.md`](docs/design/skins/README.md)。
- **目标平台**（三条线，共用同一套 `lib/` + `rust/`）：
  - **Windows 桌面**：可构建（2026-11-26 实机验证），与 Linux 线共享同一套代码；对照阅读因缺 RetainPDF 引擎不可用，详见 [`docs/PLATFORMS.md`](docs/PLATFORMS.md)；
  - **Linux 桌面**（Arch / Debian / Ubuntu / Fedora 等，打包与依赖细节见 [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md)）；
  - **Android arm64**（v1：阅读 + 本地 OCR + 划词 AI + 文本级对照；自动读取物理 DPI，触摸端新书默认宽度适配、单页可横向拖动；平板（触屏且宽度 ≥700dp）使用桌面式标题栏、单行阅读工具栏与停止操作约 3 秒后自动隐藏的顶部控件，目录/缩略图/标注/AI 与书库分类栏为悬浮面板，可在设置 → 阅读器关闭自动隐藏；手机保持顶/底双栏；规划与包依赖见 android 分支的 `docs/ANDROID_V1_PLAN.md` 与 `docs/ANDROID_PACKAGES.md`）。桌面端的 RetainPDF 版式重排引擎不上移动端。
- **零参考**：完全重写，不迁移任何旧代码。

详见 [`docs/README.md`](docs/README.md)（文档导航）、[`docs/PRODUCT.md`](docs/PRODUCT.md)（功能现状）与 [`docs/FEATURES.md`](docs/FEATURES.md)（需求规格）。

## 性能与占用

2026-12 的占用优化轮（审计 + 实施全记录见 [`OPTIMIZATION_REPORT.md`](OPTIMIZATION_REPORT.md)）：

| 维度 | 机制 |
|---|---|
| 页面位图 | LRU 双限（20 条 + 移动 96MB / 桌面 192MB 字节预算），zoom 量化复用、渲染去重、优先级队列 |
| 缓存释放 | 离开阅读器即 trim 位图 / 缩略图 / 译文缓存 + 关闭 Rust 文档 + 释放 OCR 引擎；`didHaveMemoryPressure` 同样响应 |
| OCR 引擎 | 懒加载 + 单活动模式 + 显式 `release_ocr_engine`（整书翻译运行中不释放）；ONNX 桌面 intra 线程 ≤4 |
| AI 历史 | 启动只拉窗口元数据，消息按窗懒加载，LRU 驻留 3 窗；识图 PNG 持久化后即释放内存字节 |
| AI 流式 | 80ms 节流 + 流式期纯文本、完成一次性 Markdown/LaTeX；面板/卡片细粒度 watch，流式 tick 只重建尾部气泡 |
| 批注交互 | 按页 select + 内容深比较记忆化；标记拖动层内本地状态（undo 语义不变），手势结束才持久化 |
| 翻译管线 | 整书提取单次打开 PDF + 3 页滑动窗口（峰值内存 O(单页)）；payload 流式写盘；译文 mono PDF 句柄缓存 |
| 并发 | OCR / 导入 / 文本块提取等重活统一 `spawn_blocking`；全书文本提取逐页持 pdfium 锁，渲染可插队 |
| 设置页 | 950 行巨石拆为薄壳 + 8 个 section，按键/滑杆只重建所在卡片 |
| 安装包 | 内置引擎 strip + 裁剪 Tcl/Tk 与无用标准库（288M → 259M）；打包脚本沙箱友好（无 FUSE / 只读 /var/tmp 可构建） |

用户可感知的行为变化：流式回答期间为纯文本（完成后渲染公式）；标记拖动结束才在侧栏见最终位置；
未打开过的 AI 窗口不显示消息数；离开阅读器后首次 OCR 扫描需重载模型。

## 分支策略

三个目标平台映射到两条长期分支——Windows 与 Linux 桌面共用 `main`，Android 独占 `android`（详见 [`docs/PLATFORMS.md`](docs/PLATFORMS.md)）：

| 分支 | 职责 | 构建产物 |
|---|---|---|
| `main` | Linux / Windows 桌面版（主干） | deb / rpm / AppImage（Windows 产物待 runner 建立） |
| `android` | Android arm64 版 | APK |

两条分支共享 `lib/` 与 `rust/`；平台无关的修复先落 `main`，再合并到
`android`。Android 专属改动只留在 `android` 分支。

## 目录结构

```
ZhiYue/
├── docs/                 # 文档（活文档 + 归档，见 docs/README.md）
│   ├── README.md                 # 文档导航（从这里开始）
│   ├── PRODUCT.md                # 功能现状（按实际实现整理）
│   ├── ARCHITECTURE.md           # 分层与 FFI 边界
│   ├── DATA_MODEL.md             # 数据库表结构 + ai_config 全字段
│   ├── FFI_API.md                # 81 个 FFI 命令参考
│   ├── PLATFORMS.md              # 三平台两条分支 + PlatformHost
│   ├── DEVELOPMENT.md            # 构建 / 测试 / 打包 / 扩展点 / 风险
│   ├── FEATURES.md               # 需求规格（130 条，不是现状）
│   ├── THIRD_PARTY.md            # 第三方组件与许可证
│   └── （历史文档已删除，追溯看 git log）
├── OPTIMIZATION_REPORT.md  # 占用与结构优化审计 + 实施记录（2026-12）
├── scripts/              # 构建与安装脚本
│   ├── setup.sh                  # 工具链安装（pacman 依赖 / FRB codegen）
│   ├── fetch_pdfium.sh           # 获取 pdfium 动态库（构建前置）
│   ├── download_ocr_models.sh    # 下载 OCR 模型（运行时 / 打包内置）
│   ├── build_packages.sh         # 构建 deb/rpm/AppImage
│   └── build_deb.sh              # 单独构建 deb（被 build_packages.sh 调用）
├── rust/                 # Rust 核心 lib crate（rbwa_core）
│   ├── Cargo.toml
│   ├── libpdfium/                # pdfium 动态库（fetch_pdfium.sh 下载）
│   └── src/
│       ├── api.rs        # FRB 导出层（Flutter->Rust 唯一入口）
│       ├── models/       # 共享数据模型（跨 FFI）
│       ├── db/           # SQLite 连接 + schema + FTS5 索引
│       ├── pdf/          # PDF 渲染与文本提取（pdfium-render）
│       ├── ocr/          # OCR 引擎（rapidocr-core，懒加载）
│       ├── ai/           # AI 客户端（手写 reqwest SSE 流式）+ 系统提示词
│       ├── search/       # 全文搜索（FTS5 + jieba 分词）
│       ├── export.rs     # 标注导出（Markdown/JSON）
│       ├── error.rs      # 统一错误类型
│       └── frb_generated.rs  # FRB 生成的 Rust 侧绑定（勿手改）
├── lib/                  # Flutter Dart 代码
│   ├── main.dart         # 启动初始化（窗口+FRB+SQLite）
│   ├── app.dart          # 根 widget（标题栏+主题+路由）
│   ├── router/           # go_router 配置
│   ├── core/             # 主题 / 通用组件
│   ├── features/         # 功能模块（library/reader/annotation/ai/search/screenshot/settings/shell）
│   │                     #   settings 已拆为薄壳 + widgets/ 下 8 个 section（草稿页面级共享）
│   ├── data/             # 数据层（repositories，桥接 FRB）
│   └── src/rust/         # FRB 生成的 Dart 绑定（勿手改）
├── linux/                # Flutter Linux 桌面 runner（CMake：cargo 编译 + .so/pdfium 打包进 bundle）
├── android/              # Flutter Android runner（Gradle：cargo-ndk + pdfium/模型 assets + 平台通道）
│   └── app/src/main/kotlin/.../  # ModelProvisioner（OCR 模型解压）、SystemBridge（原生路径/内存回调）
├── test/                 # 单元 / 组件 / 冒烟测试（flutter test）
├── integration_test/     # 集成测试（flutter test integration_test）
├── packaging/            # Linux 打包资源（ZhiYue.desktop / ZhiYue.spec / 图标）
├── assets/               # 应用图标（ZhiYue.png）
├── dist/                 # 分发包产物（deb/rpm/AppImage，构建时生成）
└── pubspec.yaml
```

## 仓库约定

- **截图永远不提交。** `screenshot/` 与 `screenshots/` 已加入 `.gitignore`，
  本地保留即可（UI 截图、实机验证图、反馈对照图都不进版本库）。仓库里只保留
  真正的应用资源：`assets/ZhiYue.png`、`packaging/icon/zhiyue.png`、
  `ic_launcher.png` 以及 `android/` 下的启动图标。
- 提交前跑 `flutter analyze` 与 `flutter test`，两者都应为零问题。
- `lib/src/rust/`、`rust/src/frb_generated*.rs` 由 FRB codegen 生成，勿手改。

## 快速开始

### 1. 安装工具链

```bash
sudo bash scripts/setup.sh
```

脚本会安装 cmake / ninja 等系统依赖（pacman）与 `flutter_rust_bridge_codegen`。Flutter SDK 需自行安装（脚本会检测并提示；默认路径 `~/develop/flutter`，解压后把 `bin` 加入 PATH）。详见 [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md)。

### 2. 构建与运行

```bash
# 获取 pdfium 动态库（构建前置，Rust 核心的 PDF 渲染依赖它）
bash scripts/fetch_pdfium.sh

# 重新生成 FRB 绑定（修改 rust/src/api.rs 后执行）
flutter_rust_bridge_codegen generate

# 构建（debug 或 release）-- CMake 会自动 cargo 编译 Rust 并把 .so 打进 bundle
flutter build linux --release

# 运行（可执行文件名为 ZhiYue）
./build/linux/x64/release/bundle/ZhiYue

# 或直接热重载开发
flutter run -d linux
```

OCR 模型不参与构建，运行时整页 OCR 功能需要（开发模式下载到 `~/.local/share/RBWA/models`）：

```bash
bash scripts/download_ocr_models.sh --all
```

### 3. 测试

```bash
# Rust 单元测试（系统提示词 / 数据层 / 注入防御等）
cargo test --manifest-path rust/Cargo.toml

# Dart 测试（AI 冒烟等需先 cargo build --release 生成 librbwa_core.so 供加载）
flutter test
```

### 4. 安装包

一键构建 deb / rpm / AppImage 分发包（内置双模式 OCR 模型 ~210MB）：

```bash
bash scripts/build_packages.sh
```

对照阅读引擎版 AppImage（另含精简后的 RetainPDF 引擎 ~259MB）：

```bash
bash scripts/build_retain_bundle.sh
```

当前产物量级（2026-12，x86_64）：deb ~357MB · rpm ~320MB · AppImage ~213MB（无引擎）/
~325MB（含引擎）。脚本对沙箱构建友好：rpmbuild 临时目录落在构建树内、appimagetool
免 FUSE 运行、models 优先从仓库内 android assets 或本机 dev 数据目录复制（离线可重建）。
含引擎 AppImage 构建完成后会自动把桌面 / rofi 启动链指向新包：稳定软链接
`~/AppImage/ZhiYue-retainpdf.AppImage` → `dist/` 最新含引擎包，
`~/.local/share/applications/zhiyue.desktop` 的 Exec/TryExec 指向该稳定链接
（版本号变化无需改桌面条目；脚本 `scripts/update_launcher.sh` 可单独重跑，
`ZHIYUE_SKIP_LAUNCHER=1` 可跳过自动更新）。

安装与使用方式见 [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md)。

### 5. 验证功能

应用启动后：

- 书库页：导入 PDF / 图片 → 网格展示 + 封面缩略图，支持收藏、删除、分类（拖拽归类）、检索
- 阅读器：单页 / 双滚动 / 双页三模式，缩放、翻页、进度恢复、侧栏（目录树、缩略图轨）
- 文字版 PDF：划词选区 → 高亮 / 下划线 / 删除线 / 笔记，标注侧栏 + Markdown/JSON 导出
- 扫描版 PDF / 图片：整页 OCR（高精度 / 快速双模式）→ 隐形文本层可选中；低置信度行标记 + 手动修正
- AI 侧栏：流式对话（提示词模板 / 自定义），自由截图 → 多模态识图
- 搜索：书库全局全文搜索（命中书 / 页 / 摘要 + 页内高亮）
- 数据：`~/.local/share/RBWA/rbwa.db`（SQLite WAL + FTS5 索引）

## 里程碑

| 里程碑 | 内容 | 状态 |
|---|---|---|
| M0 骨架 | 工程脚手架 + FRB 管道 + SQLite schema + UI 空壳 | ✅ 完成 |
| M1 书库 | 导入 / 网格 / 收藏 / 删除 / 分类（拖拽归类）/ 封面缩略图 / 无边框标题栏 / 主题持久化 | ✅ 完成 |
| M2 PDF 管线 | pdfium 渲染 → GPU 纹理 / 虚拟滚动 / 三视图模式 / 缩放 / 翻页 / 进度恢复 / 侧栏 | ✅ 完成 |
| M3 选区与文本层标记 | 字符盒精确选区 / 高亮 / 下划线 / 删除线 / 笔记 / 标注侧栏 / Markdown+JSON 导出 | ✅ 完成 |
| M4 AI 与识图 | 流式对话（Markdown + LaTeX）/ 提示词模板 / 历史持久化 / 自由截图 → 多模态识图 | ✅ 完成 |
| M5 整页 OCR 与图像层标记 | 扫描页自动检测 / 双模式整页扫描 / 隐形文本层 / 按页缓存 / 图片阅读 / 画笔 / 便签 / 图章 / 形状 / 拼合导出 | ✅ 完成 |
| M6 全文搜索 | FTS5 + jieba / 后台预构建 + 增量索引 / 失败终态标记 / 全局搜索跳转 / 页内高亮 | ✅ 完成 |
| 7.1.x OCR 精度 | 预处理增强 / 90° 自适应矫正 / 180° cls 矫正 / 置信度展示 / 手动修正 | ✅ 完成 |
| 占用优化（2026-12） | 缓存/OCR/AI 历史有界化与释放接线 / 流式与批注重建降 CPU / 翻译滑窗与句柄缓存 / 引擎精简 / 打包沙箱修复（见 [`OPTIMIZATION_REPORT.md`](OPTIMIZATION_REPORT.md)） | ✅ 完成 |

各里程碑的功能边界见 [`docs/PRODUCT.md`](docs/PRODUCT.md)；逐项需求见 [`docs/FEATURES.md`](docs/FEATURES.md)。

## 许可证

[GNU General Public License v3.0](LICENSE) — Copyleft：允许使用、修改与分发，但衍生作品必须以 GPL 开源
