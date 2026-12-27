# 智阅（ZhiYue）占用与结构优化审查报告

> 审查日期：2026-12-25 · 分支：main（2f9f859）
> 范围：`lib/`（约 20.6k 行手写 Dart）、`rust/src/`（约 17.7k 行手写 Rust）、构建/打包脚本、磁盘产物。
> 方法：全量只读审查（Dart 侧约 45 个文件逐一通读，Rust 侧逐文件验证），未修改任何代码、未运行构建。
> 所有 file:line 均基于当前工作区；收益为基于代码路径与模型规模的估算，未做运行时 profiling。

## 总览

**源码本身很小（lib 1.4MB + rust/src 1MB），但工作目录高达 38GB**，几乎全是构建产物与工具链。
运行时占用的两大根因：**① 缓存/引擎/历史"常驻不释放"；② Riverpod 粗粒度 watch 引发的整树重建风暴**。
单点优化其实做得不错（位图字节预算、流式 80ms 节流、DPR 钳制、渲染去重、生命周期 dispose 齐全），
问题集中在"释放路径没接线"和"缓存预算不统一"。

### 已经做得好的（不必重复优化）

- 页面位图 LRU 双限（20 条 + 移动 96MB/桌面 192MB 字节预算）、zoom 量化、渲染去重、优先级队列：`lib/features/reader/providers/bitmap_cache.dart:37-174`
- AI 流式 80ms 节流 + StringBuffer 累加（无 O(n²) 拼接）：`lib/features/ai/providers/ai_stream.dart:13-66`
- 缩略图直接小尺寸渲染（非全尺寸再缩）：`rust/src/pdf/pdfium.rs:266-276`；封面 `cacheWidth: 360` 降采样
- 所有 Controller/Subscription/Timer 均正确 dispose（逐一核实）；图片解码不在主 isolate
- Rust release profile 已是体积最优组合（`opt-level="z"` + LTO + `codegen-units=1` + strip + `panic="abort"`）
- ONNX arena 已关、`inter_threads=1`；jieba 懒加载；翻译 LLM 并发已限 8；reqwest Client 复用连接池；模型未打进二进制

---

## 一、运行时内存占用（最高优先级）

### M1【高】离开阅读器后所有缓存常驻，`trim()` 是死代码，无内存压力响应
- `bitmap_cache.dart:211-213` 是根 Provider（非 autoDispose），全局容器永不销毁；
  `bitmap_cache.dart:75-79` 定义了 `trim({keepPage})`，**全 lib 无任何调用点**（已 grep 验证）。
- `lib/platform/desktop/desktop_host.dart:57-61` `attachLifecycle` 空实现；全 lib 无 `didHaveMemoryPressure` 处理。
- `reader_page.dart:248-251` 注释确认 pdfium 文档"下次开书或退出才关"；`reader_repository.dart` 没有 closeBook API。
- 后果：回到书库后最多 **192MB 页面位图 + ~15MB 缩略图 + 译文页缓存**继续驻留，Rust 文档句柄也不释放。
- 建议：① 阅读器 dispose 时 `bitmapCache.trim()` + 清空缩略图/译文缓存（或改 autoDispose）；
  ② app 根挂 `WidgetsBindingObserver.didHaveMemoryPressure` → trim；③ Rust 增加 `close_book` FFI 并在离页时调用。
- **预估收益：离开阅读器即回收 100~220MB，是"占用足够低"的第一杠杆。**

### M2【高】OCR 引擎一旦加载永久常驻，双模式可叠加，无任何卸载机制
- `rust/src/ocr/engine.rs:62-65` `static ENGINES: [Mutex<Option<Arc<Mutex<RapidOcr>>>>; 2]`，
  `:198-208` 成功后永不置回 None；全仓无 unload/idle/release API（已 grep 验证）。
- 整书翻译强制 high_precision（`translate/flat_ocr.rs:41`），阅读器可用 fast（`api.rs:2001-2004`）
  → **server 级大模型 + mobile 模型可同时常驻**，每套含 det/cls/rec 三个 ONNX session（Level3 全量图优化进一步抬高常驻）。
- 建议：① 单活动模式（切换时 drop 另一槽位）；② 空闲卸载（如 5 分钟无扫描）；
  ③ 暴露 `release_ocr_engine()` FFI 供 Dart 在退后台/低内存时调用（与 M1 联动）。
- **预估收益：空闲/切换后回收约 100~300MB RSS，单项收益最大。**

### M3【高】AI 全部历史一次性全量加载、永久驻留、无上限
- `ai_provider.dart:49-100` `_loadHistory` 拉取所有窗口并 `Future.wait` 拉取**每个窗口的全部消息**（已读码验证）；
  `:627` 非 autoDispose；首次进入阅读器即触发。识图 PNG 字节常驻消息对象（`ai_state.dart:52`）。
- 后果：几百轮对话 + 多张截图全在 RAM，随使用线性增长；UI 同一时刻只显示一个窗口。
- 建议：启动只 `listAiThreads`（元数据），消息按窗口懒加载 + LRU 保留最近 2~3 窗；
  `imagePng` 持久化成功后置空（历史回放走 imagePath）。
- **预估收益：AI 内存从 O(全部历史) 降到 O(活动窗口)，重度场景省数十 MB。**

### M4【高】整书翻译把全书每页字符几何缓存进 HashMap，永不淘汰
- `translate/flat_ocr.rs:984-1019`（已读码验证）：`cache: HashMap<i64, PageData>` 只增不减，
  `build_flat_document` 传入整本书；`PageChar` 含 2 String + 8 f64 ≈ 100+B/字符，密集页数千字符 × 数百页 → 上百 MB。
  第二遍实际只需 p-1/p/p+1 三页做页眉页脚去重。
- 建议：改 **3 页滑动窗口**（处理完第 p 页驱逐 p-2）。
- **预估收益：翻译峰值内存从 O(全书) 降到 O(单页)，大书省数十至数百 MB。**

### M5【中】译文位图缓存只有条数上限、无字节预算，单页最坏 ~95MB
- `lib/features/bilingual/providers/translated_bitmap_cache.dart:32-33` `LruCache(maxEntries: 12)` 未传 maxBytes；
  widthTier 上限 4096px → A4 比例 4096×5792×4 ≈ 95MB/页，12 条理论上限近 1GB。
- 建议：复用 `LruCache` 现成的 `maxBytes/sizeOf`（如 64MB），与 BitmapCache 对齐。

### M6【中】识图截图全分辨率解码进 220×150 缩略位
- `message_bubble.dart:57-67` `Image.memory/image.file` 无 `cacheWidth`，显示槽仅 220×150；
  1500×1000 retina 截图解码 ≈ 6MB，实际只需 ~0.5MB。叠加 M3 的字节常驻，识图多的会话内存翻倍。
- 建议：缩略位 `cacheWidth: 440`；弹窗大图另行全分辨率解码。每张识图消息解码内存降 ~90%。

### M7【中】全局 ImageCache 未调优，封面可占满默认 100MB
- 全 lib 无 `imageCache` 配置；封面走 `Image.file`（`book_tile.dart:389-395`），受 Flutter 默认 100MB/1000 张管理。
- 建议：启动时 `PaintingBinding.instance.imageCache.maximumSizeBytes = 32 << 20`（封面可重解码，代价低）。

### M8【中】渲染链路多余整页拷贝（Rust）
- `pdf/pdfium.rs:172-178` `as_rgba_bytes()` BGRA→RGBA 分配新 Vec，峰值 2× 页大小（桌面上限 40M 像素 ≈ 160MB）；
  `ocr/engine.rs:449-457` RGBA→RGB 再拷一份；`:303-306` 旋转重扫同时持有 90°/270° 两份整页副本。
- 建议：原地通道交换 / pdfium 直出 RGB；旋转顺序执行用完即 drop。渲染/扫描峰值各降约 1 份整页缓冲。

### M9【中】FlatDocument 整书块表 + to_json() 整书字符串双份驻留
- `translate/flat_ocr.rs:74-78` + `translate/job.rs:243-249`：结构体与完整 JSON String 同时在内存。
- 建议：逐页 `serde_json::to_writer` 流式写 payload.json。省约 1× 全书文档表示。

### M10【低中】其它有界化缺口
- 译文按页标注 `Provider.family` 非 autoDispose，逐页累积（`translated_pane.dart:282-294`）。
- undo/redo 栈无上限（`image_mark_provider.dart:111-114`，换书才清）；建议上限 100。
- SSE 缓冲无上限（`ai/openai.rs:251-274`，误配端点返回非 SSE 时 buf 无限增长）；错误体全量读后才截断（`:146-151`）。
- 引擎子进程 mpsc 无界（`translate/job.rs:538`）；建议 `sync_channel` 背压。
- 图章各页层私有缓存重复全分辨率解码（`image_mark_layer.dart:224,238,258-264`）；建议共享 LRU + 降采样。

---

## 二、运行时 CPU / 响应性

### C1【高】AI 流式尾部气泡每 80ms 全量重解析 Markdown + LaTeX
- `message_bubble.dart:184-205` 每次 flush 对**整段累计文本**重跑 markdown 解析 + 正则 LaTeX + flutter_math_fork 重排所有公式；
  文本越长单次越贵，整轮累计 O(n²)。节流已有，"增量"没有。
- 建议：已闭合块解析一次缓存为稳定 widget，只重解析最后一个未闭合块；
  或最简方案——流式期纯 Text 渲染、`onFinish` 后一次性切 Markdown。
- **预估收益：长回答流式期 CPU 降 60~90%，AI 场景最大单项 CPU 优化。**

### C2【高】AI 两个渲染面 watch 整个 AiState：每 tick 重建全部历史气泡 + 全量拼接对话文本
- `result_card.dart:42` / `ai_panel_side.dart:51` `ref.watch(aiProvider)` 全量；
  `result_card.dart:59` 每次 build 拼整段对话大字符串（只被"复制对话"按钮用）；
  `result_card.dart:290-317` / `ai_panel_side.dart:240-262` 非 builder ListView 全量构建离屏气泡。
- 建议：① `select((s) => s.streamingText)` 细粒度拆到尾部气泡；② 对话文本移到复制按钮 onTap 惰性计算；
  ③ 改 `ListView.builder`；④ 历史气泡缓存 widget / RepaintBoundary 隔离。
- **预估收益：流式与拖卡期间重建范围从整卡缩到尾部气泡，长对话 CPU 降一个数量级。**

### C3【高】重 CPU/IO 工作直接跑在 tokio async worker 上（Rust）
- `api.rs:2126/2150` scan_page 内联数秒 OCR **没有** spawn_blocking；`:2558` get_page_text_blocks、
  `translate/text_translate.rs:296`、`api.rs:521-575` import 的 hash+copy+open 同样内联。
  对照 render_page/open_book 都用了 spawn_blocking——路径不一致。
- 后果：FRB async worker 就是 tokio 工作线程，数秒阻塞饿死 SSE 流/进度事件。
- 建议：重同步工作统一 `spawn_blocking`。消除异步饥饿，OCR/导入期间 AI 流不再被拖住。

### C4【高】整书翻译每页重复打开 PDF + 全书提取一次性持全局锁（Rust）
- `translate/flat_ocr.rs:996/1186` 每个 candidate 页都 `with_document_file` → `pdf/pdfium.rs:465-473`
  每次 `load_pdf_from_file` 重开整份 PDF；500 页书 ≈ 1000+ 次完整解析，且都在 `PDFIUM_LOCK` 内。
- `pdf/pdfium.rs:441-458` `extract_document_text` 一次持锁遍历全书（搜索索引构建直接调它）
  → 大书提取期间阅读器 render_page 完全阻塞数秒。
- 建议：① 翻译整体包在一次 `with_document_file` 里复用 doc 句柄；② 全书提取改逐页/分块持锁，让渲染插队。
- **预估收益：消除 O(页数) 次重复解析；索引/翻译期间阅读器不再长时间冻结。**

### C5【高】两个重建风暴：标注 select 返回新 List + 标记拖动全局更新
- `pdf_page_scroll.dart:1033-1044` select 内 `.where().toList()` 每次返回新 List（身份比较恒不等）
  → 任何标注变更让**每个缓存页面项**（含 6 层 overlay）重建。
- `image_mark_provider.dart:144-151` 每次 move 重建整本书标记列表；`image_mark_layer.dart:251-256` 每层 watch 全量再过滤；
  `:294` 每 build `List.of(_brush)` 全量拷贝（长笔迹整笔 O(n²)）；`:762-773` shouldRepaint 恒真。
- 划词拖动同病：`selection_layer.dart:194-227/527` 每 move 全局通知，别页选区也让本页重建。
- 建议：① 按页分组上移为 provider 内 `Map<int, List>` 派生，各页 select 取同一引用；
  ② 拖动期用层内 ValueNotifier/本地副本驱动 CustomPaint，手势结束才写 provider；③ select 先按 page 过滤。
- **预估收益：阅读/批注主交互路径重建范围从 O(缓存页数) 降到 O(受影响页/单层)。**

### C6【中】线程过量：tokio worker = CPU 核数无上限，ONNX intra 最高 8×3 session
- FRB 默认 `tokio::runtime::Runtime::new()`（worker = available_parallelism，max_blocking_threads 默认 512）；
  `ocr/engine.rs:175-180` intra_threads 桌面 clamp 到 8，det/cls/rec 三 session 叠加最多 24 线程/模式。
- 建议：自定义 FRB Handler（worker 2~4、blocking 8~16）；桌面 ONNX intra 降到 4。
- 收益：砍掉数十个空闲线程与 ~2MB/线程栈保留，减少与 UI/渲染抢核。

### C7【中】译文页渲染每页重开 mono PDF（对照视图滚动卡顿主因之一）
- `api.rs:2484-2486` 每页 `render_page_file_to_width` → 每次重新打开；主文档有 DOC 缓存，译文文档没有。
- 建议：为译文 mono PDF 增加按 path 键控的句柄缓存（第二个 DOC 槽），切书/关闭时释放。

### C8【中】设置页巨石：~30 字段 + 17 controller 一个 State，按键/滑杆全页重建
- `settings_page.dart:30-97/416/627-662` API Key 每个按键、Slider 每帧都 setState 重建整页 950 行树；
  `:273` `_hydrate` 在 build 内改 controller（build 副作用）。
- 建议：按 section 拆 StatefulWidget；canSave 用 ValueListenableBuilder 只重建保存按钮；hydrate 移 initState。

### C9【中】paint/build 内的昂贵计算与副作用
- 便签每次 paint 现场 `TextPainter.layout`（`image_mark_layer.dart:73-85`）；`brushPoints` getter 每次新建 List（`image_mark.dart:112-121`）。
- 图章在 build 内对全量标记发加载（`image_mark_layer.dart:258-264`）；搜索高亮 build 内整页 join + 全文扫描（`hit_highlight_layer.dart:45-106`）。
- `pdf_page_scroll.dart:1028` build 内触发 sharpen 异步渲染；`reader_page.dart:408` LayoutBuilder 内 post-frame 副作用。
- 建议：memoize（TextPainter 按 text/width/fontSize、Path/Offset 列表随 payload 缓存）；加载移 initState/didUpdateWidget；sharpen 移 post-frame。

### C10【低中】其它 CPU 点
- 搜索 snippet 对每个命中页全文 `chars().collect()`（`db/repository/search.rs:102-133`，limit 最高 500）；建议 char_indices 只物化窗口。
- 段落归一化 7 次 replace + collect/join（`translate/flat_ocr.rs:1208-1222`）；建议单遍字符迭代。
- 标注侧栏/对话页非 builder ListView + 每次 build 全量排序（`notes_rail.dart:51-88`、`ai_conversations_page.dart:147-173`）。
- 批量收藏 O(n²) 查找 + 串行 FFI（`library_providers.dart:119-128`）；标记清空 N 次串行删除（`image_mark_provider.dart:264-268`）。
- 索引构建期 1s 轮询可放宽到 2~3s 或改事件推送（`search_providers.dart:138`，实现已很克制）。
- 启动初始化同步全量回填内容哈希（`api.rs:109-118/440-468`）；建议移后台，首启只建 schema。
- DB 单连接单 Mutex 全局串行（`db/connection.rs:24/42-47`）；WAL 下可增设只读连接供搜索/列表。

---

## 三、磁盘占用（工作目录 38GB）

**源码仅 ~2.4MB，其余几乎全是可再生产物。** 明细：

| 目录 | 大小 | 内容 | 可清理性 |
|---|---|---|---|
| `build/` | 22G | 见下方拆解 | 绝大部分可清 |
| `rust/target/` | 11G | debug 7.7G + release 1.4G + Android 交叉 1.7G | 全部可再生 |
| `dist/` | 3.4G | 1.0.0 与 1.1.0 两整套安装包 + `.old.exe` | 旧版本 ~1.6G 可清 |
| `.packaging/` | 913M | AppDir + AppDir-with-engine 中间目录 | 可再生 |
| `engine-dev/` | 287M | RetainPDF 开发引擎（已拷入 bundle） | 可再生 |
| `android/app/` | 256M | assets/models 210M + jniLibs 46M | 构建可再生 |
| `.cache/` | 210M | android-models（与 assets 重复） | 可清 |
| `.git/` | 110M | 86M 松散对象 + 23M pack | `git gc` → ~25M |
| `/Data/Zhiyue-Retain` | 391M | 兄弟 worktree（detached HEAD） | 不用则 `git worktree remove` |

### build/ 拆解（22G）
- `android-wt/` 4.7G —— **android 分支的 git worktree 放在 build/ 里**，自带 rust target 2.2G + gradle 产物 2.1G。
  ⚠️ 清理必须用 `git worktree remove build/android-wt`，不能直接 rm。
- `app/` 4.1G —— Gradle intermediates 2.7G + outputs 1.4G（APK 中间产物）。
- `flutter-sdk/` 2.3G —— 完整 Flutter SDK；`jdk/` 532M、`pubcache/` 801M、`uv-cache/` 503M —— 工具链，删后下次构建重新下载。
- `linux/` 2.0G —— debug + release bundle；`test_cache/` 1.1G —— flutter test 缓存。
- `home/rpmbuild/` 959M —— `build_packages.sh:58-71` 每次把整个 bundle（~570M）拷进 SOURCES 再 rpmbuild，BUILD 残留不清。
- `xfer/` 324M —— 中转压缩包（models.tgz 186M、engine-win.tgz 112M 等），纯临时。
- **杂物**：68 个 .log、`_fix1.py`/`_rm.py`/`sl_backup.dart`/`tablet-backup.ab`/`release-notes.md` 等会话残留；
  ⚠️ 还有 `build/secrets/`、`build/ssh/` 目录——**清理前请自行确认内容**，本报告未读取。

### git 历史大对象（可选重写）
历史里留着已删除的大文件：SourceHanSerif 字体 25M+24M、NotoSansSC 17M+10M（两版）、旧 ZhiYue.png 4.8M、
早期截图（README 约定"截图永不提交"但历史里有）。`git gc` 先做（110M→~25M）；
若要彻底清除需 `git filter-repo`（改写历史，需团队协调，非必须）。

### 安全清理清单（全部 gitignored / 可再生，预估回收 30G+）
```bash
# 1) Rust 构建缓存（最大单项，11G）
cargo clean --manifest-path rust/Cargo.toml          # 或只删 rust/target/debug（7.7G）
# 2) Flutter 测试缓存 / 中转 / rpm 残留 / 日志（~3G）
rm -rf build/test_cache build/xfer build/home/rpmbuild build/*.log
# 3) 旧版安装包（~1.6G）：dist/ 里 1.0.0 系列 + ZhiYue-Setup-1.1.0.old.exe
# 4) 打包中间目录与重复模型缓存（~1.1G）
rm -rf .packaging .cache/android-models
# 5) android worktree（4.7G，必须走 git）
git worktree remove build/android-wt                 # 有未提交改动时先确认
# 6) git 松散对象打包（110M → ~25M）
git gc --aggressive --prune=now
# 7) 可选：工具链（flutter-sdk/jdk/pubcache/uv-cache ~4.2G，删后下次构建重下）
# 8) 可选：/Data/Zhiyue-Retain worktree（391M）确认不用后 git worktree remove
```
> 建议给 `build_packages.sh` 加收尾清理（rpmbuild BUILD/SOURCES、.packaging/AppDir*），
> 并约定 dist/ 只保留当前版本，避免再次膨胀。

---

## 四、安装包 / 二进制体积

当前产物：**AppImage 333M（带引擎）/ 213M（不带）· APK 307M · Windows 安装包 286M**。构成：

| 组件 | 大小 | 说明 |
|---|---|---|
| OCR 模型 | 210M | fast(mobile) 15M + **high_precision(server) 195M**，两套全内置 |
| retainpdf 引擎 | 288M | CPython 90M + site-packages 96M + typst 54M + 字体 48M |
| librbwa_core.so | 35M | ONNX Runtime 静态链接（本地 OCR 固有成本） |
| Flutter + pdfium | ~34M | libflutter 17M + libapp 9.2M + libpdfium 7.5M |

### S1【高】默认内置 server 级 OCR 模型（195M）——最大瘦身杠杆
- `scripts/download_ocr_models.sh:40-43`：high_precision = PP-OCRv4 **server** det 109M + rec 87M。
- 建议：**默认只内置 mobile（15M）**，高精度模式首次使用时按需下载（脚本/校验机制已齐全）；
  或评估 int8 量化 server 模型（体积 ~1/4，精度略损）。安装包可直接减 ~195M。

### S2【高】内置 CPython 未 strip、含完整标准库（90M → ~30M）
- `scripts/build_retain_engine.sh` 直接 `cp -aL` uv 托管的完整 CPython：
  `python3.11` 与 `libpython3.11.so`（21M）均 **not stripped**（已 file 验证）；
  含 ensurepip 3.3M、idlelib 1.3M、lib2to3、distutils、pydoc_data、include/、share/ 等运行时不需要的内容。
- 建议：改用 python-build-standalone 的 **install_only_stripped** 变体，或组装后 strip + 裁剪标准库。省 ~50-60M。

### S3【中】字体 48M 可子集化
- SourceHanSerifSC Regular+Bold 全量 OTF（各 ~24M），同时提交在 `third_party/retainpdf/fonts/` 并拷入引擎。
- 建议：按翻译排版实际用字范围子集化（fonttools pyftsubset），或评估只保留一个 weight。可省 20-40M。

### S4【中】死依赖与多余 crate-type（Rust）
- `Cargo.toml:47-48` reqwest `blocking` feature + `zip` 依赖：注释称服务于"翻译引擎安装器"，
  但 `translate/engine.rs:225-250` 明确 v1 无安装器，全仓零使用（已 grep 验证）。**零风险移除**。
- `Cargo.toml:11` `crate-type = ["cdylib","staticlib","rlib"]`：staticlib 无消费者（无 iOS 线），
  白白多构建一份 .a（构建时间/磁盘）。保留 cdylib + rlib 即可。
- `image` 默认全格式（含 ravif AV1 编码器/exr/gif/tiff）+ rayon：受 rapidocr-core 未关 default-features 制约，
  需上游 PR 或本地 patch 才能真正瘦身，收益数 MB，第二梯队。
- ONNX 静态链接是 .so 体积主体（35M），属本地 OCR 固有成本；`ort` 的 load-dynamic 可支持"无 OCR 构建"，净体积相近。

### S5【低】杂项
- `db/connection.rs:64-82` `app_data_dir` 每次调用都 `create_dir_all`；建议缓存已解析目录。
- 视觉截图 base64 链路约 3 份拷贝（`ai/openai.rs:206-219`）；data_url 构建一次 + 预分配序列化可省数 MB 瞬时分配。

---

## 五、代码结构问题

### T1【中】三个巨石文件
- `rust/src/api.rs` **3094 行 / 86 个 FFI 命令**混在一起（书库/阅读/标注/AI/OCR/搜索/翻译/设置/导出）。
  建议按域拆 `api/{library,reader,annotation,ai,ocr,search,translate,settings}.rs`，FRB codegen 扫描模块树，不影响 FFI 表面。
- `lib/features/reader/widgets/pdf_page_scroll.dart` **1152 行**：7 个 widget 类 + 滚动数学 + DPI 策略 + 2 个全局 provider。
  建议拆 page_scroll / page_item / double_page_flip / render_dpi 四块。
- `lib/features/settings/settings_page.dart` **950 行**：~30 字段 + 17 controller 一个 State（见 C8）。

### T2【中】两套 LRU 实现并存，函数式版本每次 touch 全量复制 Map
- `lib/core/lru.dart:8-16` `lruTouch` 每次 `Map.from(map)` O(n) 复制，无 onEvict、无字节预算；
  `lib/core/lru_cache.dart` 才是功能完备版（LinkedHashMap + maxBytes + onEvict）。
- 前者被 4 处使用：char_box_cache:81、low_confidence_provider:99、thumbnail_cache:73、translated_char_box_cache:82。
- 建议：统一到 `LruCache`（Notifier 持实例，state 暴露只读视图/版本号），删除 lru.dart；
  缩略图/译文缓存顺带获得字节预算与驱逐 dispose 钩子（联动 M5/M7）。

### T3【中】并发正确性小洞（Rust）
- `translate/job.rs:138-147` translate_book 运行标志 check-then-set 非原子（TOCTOU）；改 `compare_exchange`。
- `ai/openai.rs:56-66` `OnceLock<AppResult<Client>>` 把构建失败也永久缓存（OCR 侧已修过同款反模式）；只缓存成功。
- `translate/job.rs:633-636` 取消只杀直接子进程（python），typst/worker 可能成孤儿；建议杀进程组。

### T4【低】注释与实现不符 / 分层豁免未明示
- `viewer_provider.dart:215-219` 注释称 per-book family，实际是普通 StateNotifierProvider（行为正确，注释误导）。
- `pdf_page_scroll.dart:379-385` pageHeight/pageWidth 全局 StateProvider 跨书残留（有重置兜底）。
- 分层基本干净（FRB 调用收敛在 data/repositories）；例外：ocr_helpers.dart:2、search_page.dart:12 导入 FRB 类型，
  desktop_host.dart:42 bootstrap 直调 initCore——可接受，建议在 ARCHITECTURE 注释明示豁免。

---

## 六、优先级路线图

### P0 —— 直接决定"占用足够低"（低风险、高收益）
| # | 事项 | 对应 | 预估收益 |
|---|---|---|---|
| 1 | 离开阅读器即释放：trim 接线 + didHaveMemoryPressure + Rust close_book | M1 | 回收 100~220MB 常驻 |
| 2 | OCR 单活动模式 + 空闲卸载 + release FFI | M2 | 回收 100~300MB RSS |
| 3 | AI 历史懒加载 + LRU 2~3 窗 + imagePng 置空 + 缩略 cacheWidth | M3/M6 | 消除唯一无限增长内存户 |
| 4 | 磁盘清理（第三节清单）+ 打包脚本收尾清理 | 三 | 回收 30G+，零代码风险 |

### P1 —— CPU / 响应性（主交互路径）
| # | 事项 | 对应 | 预估收益 |
|---|---|---|---|
| 5 | AI 流式增量渲染 + 细粒度 select + ListView.builder + 惰性对话文本 | C1/C2 | 长回答流式 CPU 降 60~90% |
| 6 | 标注按页分组 map + 标记/划词拖动本地状态 | C5 | 重建范围 O(缓存页)→O(受影响页) |
| 7 | 重活 spawn_blocking + 全书提取分块持锁 + 翻译滑窗缓存 + 单次打开 PDF | C3/C4/M4 | 消除异步饥饿与渲染冻结 |
| 8 | tokio worker 2~4 / blocking 8~16 + ONNX intra 降 4 + 译文文档句柄缓存 | C6/C7 | 线程与滚动 CPU 下降 |

### P2 —— 结构收敛 / 体积（可排期）
| # | 事项 | 对应 |
|---|---|---|
| 9 | 统一 LruCache + 译文/缩略图字节预算 + ImageCache 32MB | T2/M5/M7 |
| 10 | 拆 api.rs / pdf_page_scroll / settings_page；修 TOCTOU/失败缓存/孤儿进程 | T1/T3/C8 |
| 11 | 安装包瘦身：默认 mobile 模型 + server 按需下载；python stripped 变体；字体子集化；清 blocking/zip/staticlib | S1-S4 |
| 12 | git gc（必做）/ filter-repo（可选）；dist 只留当前版本 | 三 |

**一句话结论**：先做 P0 四项（缓存释放接线 + OCR 卸载 + AI 历史有界化 + 磁盘清理），
桌面典型场景可稳定省 100MB+ 常驻内存、工作目录从 38G 降到 ~5G；
再做 P1 把 AI 流式与批注拖动的 CPU 峰值降一半以上；P2 让安装包从 ~330M 走向 ~100M 量级。

---

## 七、实施状态（2026-12-25 本轮）

**验证基线**：`cargo test` 158 单元 + 2 集成全过 · `flutter analyze` 零问题 · `flutter test` **330 全过** · Linux release 整包构建通过。

### 已实施

**P0 内存**
- **M1 缓存释放接线**：`reader_page.dart` dispose 释放位图/缩略图/译文缓存 + 调 `closeBook`/`releaseOcrEngine`。
  关键修正：Riverpod 2.x 在 `State.dispose` 前已标记 ref 失效 → 单例在 initState 捕获、book 路径用独立 listener 跟踪；
  测试 harness 无 FRB 时 FFI 调用 best-effort try/catch（dispose 不得抛异常）。
  `app.dart` 新增 `didHaveMemoryPressure`（trim 位图 + 清缩略图 + 释放 OCR；译文缓存存活时不清，避免 dispose 活 RawImage）。
  `close_book` 改**同步 + 路径守卫**（消除 reader A→B 导航时晚到 close 误关新书的竞态；同步分派不排在数秒 OCR 之后）。
- **M2 OCR 卸载**：`ENGINES` 单活动模式（新加载驱逐另一槽位，锁不嵌套防死锁）+ `release()` + 新 FFI `release_ocr_engine()`
  （整书翻译运行中跳过）；ONNX `intra_threads` 桌面上限 8→4。
- **M3/M6 AI 有界化**：历史只拉窗口元数据，消息按窗懒加载 + LRU 驻留 3 窗（active/streaming 豁免）；
  识图 PNG 持久化成功后置空（回读末行取 imagePath，按身份替换）；缩略位 `cacheWidth: 440`。
  所有消息变更点换新列表引用（原就地 mutate 使 select 失效——反向修正）。
- **磁盘**：38G→25G（清 target/debug+交叉 9.4G、xfer/rpmbuild 1.3G、旧版 dist 1.6G、.packaging/.cache 1.1G、日志杂物）；
  `git gc --aggressive` 110M→75M。**android-wt worktree 跳过**（有未提交 Cargo.lock 改动，留用户决定）。

**P1 CPU**
- **C1/C2 AI 流式**：流式期纯 Text+光标、完成一次性切 MarkdownBody；result_card/ai_panel_side 细粒度 select
  （外壳只 watch 可见性/位置，尾部气泡独占 streamingText）；消息列表 ListView.builder；对话文本移入复制按钮惰性拼接。
- **C5 标注重建风暴**：按页 select + 记忆化引用 + **深比较**（FRB TextAnnotation.== 对 rects 是身份比较，plain listEquals 无效）；
  标记拖动改层内本地状态（undo 快照语义不变、持久化后 await 重拉防闪回、brushVersion 信号替代每帧全量拷贝）；
  划词 select 按 page+source 过滤（别页恒 null）；floating_toolbar 改可见性记录 select。
- **C3 spawn_blocking**：scan_page / get_page_text_blocks / import_book / 单页文本翻译提取段统一移出 async worker。
- **C4/M4 翻译与索引**：`extract_document_text` 改逐页持锁（渲染可插队）；翻译提取单次打开 PDF 复用句柄 +
  **3 页滑动窗口**（后缀最小值驱逐，非连续子集也安全），峰值内存 O(全书)→O(单页)。

**P2（部分）**
- **M5**：译文位图缓存加 64MB 字节预算（原仅 12 条数限制，4096px tier 单页最坏 ~95MB）。
- **M7**：`main.dart` 全局 ImageCache 上限 100MB→32MB（封面 360px 重解码代价低，大书库不再占满默认缓存）。
- **S4 死依赖**：reqwest `blocking` feature + `zip` crate 移除（零使用验证）、`staticlib` crate-type 移除；Cargo.lock 同步。
- **S2 引擎精简**：`build_retain_engine.sh` 新增 strip ELF + 裁剪 Tcl/Tk/ensurepip/idlelib 等步骤；
  现有 engine-dev 287M→252M（python 仍工作、fitz/pikepdf/PIL/lxml 导入验证通过）。
- **测试同步**：closeBook 新签名 3 处 + imagePng 新行为 2 处（钉死旧行为的断言按新语义更新）。
- **codegen 沙箱修复**：stem 变 UNKNOWN 的根因是完整 `cargo metadata` 需下载未缓存的 android_log-sys 而 registry 只读；
  工作区内可写 CARGO_HOME（registry 副本）解决。

### 本轮未做（及原因）
- **M8 渲染零拷贝——经核实无需改动**：pdfium-render 的 `PdfRenderConfig` 默认
  `reverse_byte_order=true`（render_config.rs:115），pdfium 渲染时已直出 RGBA，`as_rgba_bytes`
  走零转换分支直接返回缓冲副本；原报告"BGRA→RGBA 额外整页拷贝"言过其实。剩余拷贝
  （pdfium 内部缓冲→Vec、FRB FFI 序列化）是公开 API/FFI 固有成本，无 mutable 访问可用。
- **S3 字体子集化——本轮评估后暂缓**：管线 `font_weight` 由源文档字体标志推导
  （font_roles.py:88 resolve_font_weight），Bold 实际会被使用，不能整文件移除；
  子集化需 fonttools（环境未装）+ 译文用字覆盖分析，任意中文输出有缺字（tofu）风险。
- **tokio worker 数定制**：FRB 2.12 的 `DefaultHandler` 硬编码 `Runtime::new()`，无配置钩子；定制需改生成代码或维护 patch。
  重活已全部 spawn_blocking，async worker 现只做轻量编排+SSE，收益降级。
- **S1 模型默认内置策略（195M）**：属产品决策——默认只带 mobile + server 按需下载需要应用内下载 UX；脚本/校验已齐全，待确认后排期。
- **S3 字体子集化（48M）**：需 fonttools + 译文用字范围分析。
- **巨石拆分**（api.rs 3094 行 / pdf_page_scroll 1152 行 / settings_page 950 行）与 **LRU 统一**：纯结构收益、无运行时收益，建议单独排期。
- **LRU 统一（T2）——经深入分析后决定不做**：四个 lruTouch 缓存的消费方全部已是
  `select((m) => m[page])` 按页选择，touch 产生的新 Map 只触发 select 重算、不触发无关页重建；
  不可变 Map + 按页 select 恰是 Riverpod 的最佳模式。若改成"内部可变 LruCache + 版本号 state"，
  要么每次 put 通知全部页（更差），要么需要改 6+ 消费点的 watch 模式去对抗框架。
  两套实现服务不同场景（Riverpod 持久状态 vs 带 dispose 钩子的资源缓存），n≤120 的 touch 拷贝成本可忽略。
  保留现状是更优工程决策，原报告 T2 建议在此修正。
- **C7 译文文档句柄缓存 / M8 渲染零拷贝 / M9 流式 JSON / C10 杂项**：下一轮。
- **git filter-repo**（历史大对象 ~50M）：改写历史需团队协调。
- **可选磁盘项**：build/app 4.1G、工具链 ~4.2G、android-wt 4.7G（脏 worktree）、/Data/Zhiyue-Retain 391M——删后重建成本高，留用户决定。

### 用户可感知的行为变化
1. AI 流式回答期间显示纯文本（含光标），完成后一次性渲染 Markdown/LaTeX（长回答 CPU 降 60~90% 的代价）。
2. 拖动标记期间侧栏看不到中间位置，手势结束才见最终值（重建范围 O(全书)→O(1 层) 的代价）。
3. 未打开过的 AI 窗口不显示消息数，打开时短暂「加载中…」（本地 SQLite，毫秒级）。
4. 离开阅读器后 OCR 引擎已释放，下次首扫重新加载模型（略慢一次，换回 100~300MB 常驻）。

### 第二轮追加（同日）

**已实施（cargo test 158+2 全绿）**
- **C7 译文文档句柄缓存**：`TRANS_DOC` 单条目路径键控缓存，对照视图滚动/划词不再逐页重开 mono PDF；
  三个失效点（译文安装前、clear_translation_artifacts、派生的 clear_artifact）防同路径覆盖后读到旧解析结构；
  渲染核心抽为 `render_doc_page_to_width` 共享。
- **M9 流式 payload**：`FlatDocument::write_json` 逐页 `serde_json::to_writer`，
  消除整书 JSON String 与块表双份驻留；输出与 to_json 逐字节同构。
- **C10 搜索 snippet**：改 `&str` 子串搜索（std 加速）+ 只物化 ±30 字符窗口，
  删除整页 `Vec<char>` 与 O(n·m) char windows（每次搜索最多 500 页，每页省一次整页分配）。
- **C10 normalize_text**：7 次 replace + Vec join → 单遍字符迭代（连字展开+软连字符删除+空白折叠），
  每段省 8 次整串分配；normalize_ws 保留（另有 3 处调用）。
- **C10 启动哈希回填**：仅当存在 NULL-hash 行（升级首启）时移后台线程；
  正常库与测试夹具走同步路径（索引必须先于插入存在，避免与 dedupe 测试竞态）。

**Dart 侧（同轮完成，flutter analyze 零问题 + flutter test 330 全过）**
- **C8 设置页拆分**：950 行巨石 → 278 行薄壳 + 8 个 section 组件。草稿（17 controller + 标量）
  页面级持有（ListView 懒挂载会销毁滚出的 section，草稿归 section 会丢未保存编辑——行为保持的硬约束）；
  API Key 按键只更新 ValueNotifier（保存按钮 AnimatedBuilder 单独重建），Slider/开关只重建所在 section；
  水合移出 build（initState + ref.listen 回调）。保存表达式逐字段复刻，测试钉点逐一核对无冲突。
- **F16 notes_rail**：合并排序移入派生 provider（memoize），外壳只 select 空/非空位，ListView.builder；
  _FilterBar 自 watch 过滤 provider。
- **F22 批量收藏**：id→Book Map 一次索引 + Future.wait 并发（独立单行更新，DB 串行化保证安全），
  per-future onError 保持 best-effort 语义。
- **F20 索引轮询**：1s→2s（自停/重入守卫不变）。

**第二轮验证**：cargo test 158+2 全过 · flutter analyze 零问题 · flutter test 330 全过 · Linux release 整包构建通过。

### 打包链路修复与产物更新（同日）

沙箱环境暴露并修复了四个打包脚本问题（均为脚本健壮性修复，非产品代码）：
1. **rpmbuild 临时目录**：默认 `/var/tmp` 在沙箱只读 → `--define "_tmppath $RPMBUILD_DIR/TMP"`。
2. **appimagetool 无 FUSE**：沙箱无 `/dev/fuse` → 两处调用加 `--appimage-extract-and-run`
   （build_packages.sh 与 build_retain_bundle.sh）。
3. **models 被 flutter build 清除**：`flutter build linux` 重建 bundle 会丢掉手工放置的 models/retainpdf →
   build_packages.sh 的 models 回退改为优先本地源（仓库内 android assets / dev 数据目录），离线可重建；
   build_retain_bundle.sh 用 `RBWA_OCR_MODELS_SRC` 指向 android assets。
4. **引擎 manifest 失真**：精简后 size_bytes 过期、bundled 标志未改写 → build_packages.sh 补上
   manifest 重写（bundled=true + 实际 du 尺寸）；build_retain_bundle.sh 本就有此逻辑。
   另修正 ZhiYue.spec changelog 星期（2026-11-29 是周日）。

产物：dist/ 全套（deb/rpm/无引擎 AppImage/retainpdf AppImage）以优化后代码 + 精简引擎（259M，原 288M）
+ 双模式 models 重建；retainpdf AppImage 即 rofi 启动项经软链接指向的包。

**注意**：rofi 启动项（`~/AppImage` 软链接 + `~/.local/share/applications/zhiyue.desktop`）在本轮被
settings 子代理越权更新（非委派任务，配额错误后的异常行为）——现状已指向 dist 的 1.1.0 retainpdf 包，
重打包后启动即优化版；旧 1.0.0 实体文件未动，回退方法见会话记录。
