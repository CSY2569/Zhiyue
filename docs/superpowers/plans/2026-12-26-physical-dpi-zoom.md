# 按屏幕物理 DPI 校准缩放基准 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让阅读器的 100% 等于纸张在屏幕上的物理尺寸，默认/恢复缩放为 100%，按显示器自动校准并支持手动微调，同时保留旧书首次打开时的缩放观感。

**Architecture:** Linux 通过 GDK 原生方法通道读取当前显示器的逻辑/物理尺寸；Windows 用现有 `screen_retriever` 识别屏幕、以 96 逻辑 PPI 兜底。一个校准控制器按显示器维护手动系数并提供 `K = lppEff / 72`；阅读器把 `userZoom` 与 `K` 合成为内部 `displayScale`，页面布局、渲染和位图缓存都使用内部倍率。旧书的 `zoom` 由 Rust 在一个事务里按当前 `K` 换算一次。

**Tech Stack:** Flutter/Dart、Riverpod、Rust + rusqlite、flutter_rust_bridge 2.12、Linux GTK/GDK、screen_retriever。

## Global Constraints

- 语义：`100% = PDF 页面按真实印刷尺寸显示`；默认、首次打开、恢复缩放均为 100%。
- 缩放范围：`0.1–4.0`（10%–400%）；工具栏步进仍是 10 个百分点。
- `userZoom` 是物理百分比，持久化到 `reading_progress.zoom`；`displayScale = userZoom × K` 只用于显示/渲染/缓存。
- 自动数据：Linux GDK 当前显示器的逻辑宽高 + 物理毫米；Windows 无物理数据，`baseLppi = 96`。
- 手动系数按显示器保存到 settings KV：`reader_display_calibration_v1`。
- 旧书迁移：每个旧进度行第一次打开时用当时有效的 K 原子换算一次并写入 `zoom_basis = 2`；不批量迁移未打开的书。
- 迁移写回失败必须中止打开，绝不能在旧缩放上继续进入阅读器并保存。
- 缓存预算不变：桌面 192 MB / 20 条，Rust 单页上限 40 MP（桌面）。
- 不做空闲轮询；只在启动/进入阅读器/打开设置/窗口事件/显示器事件时查询。
- 不修改 Android 分支专属文件；不做 Windows EDID 自动读取；不做适应宽度。
- 生成物 `rust/src/frb_generated*`、`lib/src/rust/**` 必须通过 `flutter_rust_bridge_codegen generate` 更新，不能手改。
- 仓库约定：不要提交 `build/`、`dist/`、截图或 AppImage 构建导致的 `pubspec.lock` 镜像 URL 改动。
- 所有命令中的 Flutter/Rust 环境：

```bash
export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" \
  PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup \
  CARGO_HOME="$PWD/build/cargo-home" \
  PATH="$PWD/build/flutter-sdk/bin:/home/icefish/.cargo/bin:$PATH"
```

下方每个命令块都假定当前 shell 已执行上面的 export（或使用等价环境）。

## File Map

- `rust/src/db/schema.rs` — schema v13；`reading_progress.zoom_basis`；新库默认值。
- `rust/src/db/connection.rs` — v12→v13 迁移；旧库补齐列；迁移测试。
- `rust/src/db/repository/progress.rs` — `save` 写物理基准；原子 `restore_for_scale`；新单测。
- `rust/src/api.rs` — `RestoreProgressResult`、`restore_progress`。
- `lib/platform/display_metrics.dart`（新）— `MonitorMetrics`、LPPI 计算、显示器选择。
- `lib/platform/platform_host.dart`、`lib/platform/desktop/desktop_host.dart` — 平台查询与显示事件桥。
- `linux/runner/my_application.cc` — GDK 方法通道 `com.zhiyue/display`。
- `lib/features/reader/providers/display_calibration.dart`（新）— 校准状态、控制器、存储、provider。
- `lib/features/reader/zoom_levels.dart`（新）— 缩放常量与双击切换。
- `lib/features/reader/providers/reader_scale.dart`（新）— 显示倍率 provider。
- `lib/features/reader/providers/viewer_provider.dart` — 默认值、范围、迁移调用、保存。
- `lib/data/repositories/reader_repository.dart` — `restoreProgress`。
- `lib/features/reader/widgets/pdf_page_scroll.dart` — 全部显示几何改用 `displayScale`。
- `lib/features/reader/providers/bitmap_cache.dart` — 动态档位上限、DPR 缓存键。
- `lib/features/bilingual/widgets/translated_pane.dart`、`lib/features/annotation/widgets/selection_layer.dart` — 跟随新缩放语义。
- `lib/features/settings/widgets/display_calibration_row.dart`（新）、`display_calibration_page.dart`（新）、`reader_section.dart` — 设置入口与校准页。
- `lib/main.dart` — 启动校准查询、注册显示器事件。
- `test/helpers/display_calibration.dart`（新）— 测试用假源/假存储/种子 provider。
- 对应 Rust/Flutter 测试、`docs/FEATURES.md`、`docs/PRODUCT.md`、`docs/DATA_MODEL.md`、`docs/DEVELOPMENT.md`。

---

## Task 1: Rust 缩放基准、schema v13 与原子旧书迁移 API

**Files:**
- Modify: `rust/src/db/schema.rs`
- Modify: `rust/src/db/connection.rs`
- Modify: `rust/src/db/repository/progress.rs`
- Modify: `rust/src/models/progress.rs`（注释）
- Modify: `rust/src/api.rs`
- Regenerate: `rust/src/frb_generated.rs`、`lib/src/rust/**`
- Test: `rust/src/db/repository/progress.rs`、`rust/src/db/connection.rs`

**Interfaces:**
- `progress_repo::restore_for_scale(conn: &Connection, book_id: i64, scale_factor: f64) -> AppResult<Option<ReadingProgress>>`
- `api::restore_progress(book_id: i64, scale_factor: f64) -> RestoreProgressResult { progress: Option<ReadingProgress>, error: Option<String> }`
- 新保存写 `zoom_basis = 2`；旧行迁移前 `zoom_basis = 1`。
- 生成后的 Dart 名称为 `rust.restoreProgress(bookId:, scaleFactor:)`，结果类 `rust.RestoreProgressResult`。

- [ ] **Step 1: 写 progress repository 的失败测试**

在 `rust/src/db/repository/progress.rs` 文件末尾追加：

```rust
#[cfg(test)]
mod tests {
    use super::*;
    use crate::db::schema::SCHEMA_SQL;
    use crate::models::progress::ViewMode;
    use rusqlite::{params, Connection};

    fn conn() -> Connection {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(SCHEMA_SQL).unwrap();
        conn.execute(
            "INSERT INTO books (id, title, original_path, stored_path, file_type) \
             VALUES (1, 'b', '/o', '/s', 'pdf')",
            [],
        )
        .unwrap();
        conn
    }

    fn insert_legacy(conn: &Connection, zoom: f64) {
        conn.execute(
            "INSERT INTO reading_progress \
             (book_id, page, zoom, view_mode, zoom_basis, updated_at) \
             VALUES (1, 7, ?1, 'double_page', 1, '2020-01-01 00:00:00')",
            params![zoom],
        )
        .unwrap();
    }

    #[test]
    fn restore_converts_legacy_zoom_once_and_keeps_other_fields() {
        let conn = conn();
        insert_legacy(&conn, 2.4);

        let restored = restore_for_scale(&conn, 1, 1.5).unwrap().unwrap();
        assert!((restored.zoom - 1.6).abs() < 1e-9);
        assert_eq!(restored.page, 7);
        assert_eq!(restored.view_mode, ViewMode::DoublePage);
        assert_eq!(restored.updated_at, "2020-01-01 00:00:00");

        let basis: i64 = conn
            .query_row(
                "SELECT zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(basis, 2);

        let again = restore_for_scale(&conn, 1, 4.0).unwrap().unwrap();
        assert!((again.zoom - 1.6).abs() < 1e-9);
    }

    #[test]
    fn restore_clamps_to_the_supported_zoom_range() {
        let conn = conn();
        insert_legacy(&conn, 0.3);
        assert!((restore_for_scale(&conn, 1, 4.0).unwrap().unwrap().zoom - 0.1).abs() < 1e-9);
        conn.execute("DELETE FROM reading_progress", []).unwrap();

        insert_legacy(&conn, 4.0);
        assert!((restore_for_scale(&conn, 1, 0.5).unwrap().unwrap().zoom - 4.0).abs() < 1e-9);
    }

    #[test]
    fn restore_rejects_invalid_scale_factors() {
        let conn = conn();
        for bad in [0.0, -1.0, f64::NAN, f64::INFINITY] {
            assert!(restore_for_scale(&conn, 1, bad).is_err(), "bad factor {bad}");
        }
    }

    #[test]
    fn restore_returns_none_when_no_progress_exists() {
        let conn = conn();
        assert!(restore_for_scale(&conn, 1, 1.5).unwrap().is_none());
    }

    #[test]
    fn save_writes_physical_basis() {
        let conn = conn();
        save(&conn, 1, 3, 1.0, ViewMode::Single).unwrap();
        let (zoom, basis): (f64, i64) = conn
            .query_row(
                "SELECT zoom, zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .unwrap();
        assert!((zoom - 1.0).abs() < 1e-9);
        assert_eq!(basis, 2);
    }
}
```

- [ ] **Step 2: 写 schema v12→v13 迁移的失败测试**

在 `rust/src/db/connection.rs` 的测试模块追加：

```rust
    /// A v12-era database: reading_progress still lacks `zoom_basis`.
    fn v12_progress_db() -> Connection {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(SCHEMA_SQL).unwrap();
        conn.execute_batch(
            "ALTER TABLE reading_progress DROP COLUMN zoom_basis;
             DELETE FROM schema_version;
             INSERT INTO schema_version (version) VALUES (12);
             INSERT INTO books (id, title, original_path, stored_path, file_type) \
                 VALUES (1, 'b', '/o', '/s', 'pdf');
             INSERT INTO reading_progress \
                 (book_id, page, zoom, view_mode, updated_at) \
                 VALUES (1, 7, 2.4, 'double_page', '2020-01-01 00:00:00');",
        )
        .unwrap();
        conn
    }

    #[test]
    fn migrate_v12_to_v13_marks_existing_progress_legacy() {
        let conn = v12_progress_db();
        migrate(&conn).unwrap();

        let v: u32 = conn
            .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
            .unwrap();
        assert_eq!(v, SCHEMA_VERSION);
        assert!(has_column(&conn, "reading_progress", "zoom_basis").unwrap());

        let (zoom, basis): (f64, i64) = conn
            .query_row(
                "SELECT zoom, zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .unwrap();
        assert!((zoom - 2.4).abs() < 1e-9);
        assert_eq!(basis, 1);

        // A save performed after the upgrade is in the new (physical) basis.
        crate::db::repository::progress::save(
            &conn,
            1,
            9,
            1.0,
            crate::models::progress::ViewMode::Single,
        )
        .unwrap();
        let basis: i64 = conn
            .query_row(
                "SELECT zoom_basis FROM reading_progress WHERE book_id = 1",
                [],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(basis, 2);

        // Idempotent.
        migrate(&conn).unwrap();
    }
```

- [ ] **Step 3: 运行 Rust 测试确认失败**

```bash
cd rust && cargo test db::repository::progress
```

Expected: compile failure because `restore_for_scale` and `zoom_basis` do not exist yet.

- [ ] **Step 4: 更新 schema v13 和新表 DDL**

`rust/src/db/schema.rs`：

```rust
/// 13: `reading_progress.zoom_basis` -- `zoom` becomes a physical-percentage
/// factor; legacy rows keep basis 1 and are converted on their first read.
pub const SCHEMA_VERSION: u32 = 13;
```

`reading_progress` 的建表语句改成：

```sql
CREATE TABLE IF NOT EXISTS reading_progress (
    book_id     INTEGER PRIMARY KEY,
    page        INTEGER NOT NULL DEFAULT 1,
    zoom        REAL NOT NULL DEFAULT 1.0,      -- 100% = actual printed size
    view_mode   TEXT NOT NULL DEFAULT 'single', -- 'single' | 'double_scroll' | 'double_page'
    zoom_basis  INTEGER NOT NULL DEFAULT 2,     -- 1 = legacy, 2 = physical
    updated_at  TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
);
```

同步更新 `rust/src/models/progress.rs` 中 `ReadingProgress.zoom` 的注释为默认 1.0 / 物理百分比。

- [ ] **Step 5: 实现 v12→v13 迁移与缺表保护**

`rust/src/db/connection.rs`：

1. 在 `has_column` 附近加入：

```rust
fn has_table(conn: &Connection, table: &str) -> bool {
    conn.query_row(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?1",
        rusqlite::params![table],
        |_| Ok(()),
    )
    .is_ok()
}
```

2. 在 `migrate_body` 的 match 中，`Some(11)` 后加：

```rust
        Some(12) => {
            tracing::info!("migrating schema 12 -> 13 (reading_progress.zoom_basis)");
            record_version(conn)?;
        }
```

3. 在 match 之后、现有索引检查之前加入幂等补列（覆盖从更早版本直接跳到这里、以及中断的 ALTER）：

```rust
    // v13: existing progress rows are legacy until they are first opened.
    // Guard the table because some focused migration tests build partial
    // databases; production always runs SCHEMA_SQL first.
    if has_table(conn, "reading_progress")
        && !has_column(conn, "reading_progress", "zoom_basis")?
    {
        conn.execute_batch(
            "ALTER TABLE reading_progress ADD COLUMN \
             zoom_basis INTEGER NOT NULL DEFAULT 1;",
        )?;
    }
```

4. 确认原有从旧版本开始的迁移分支都会先 `record_version`（值为新的 `SCHEMA_VERSION`），随后经过上面的补列逻辑；不要仅依赖 `Some(12)`。

- [ ] **Step 6: 实现进度 repository**

`rust/src/db/repository/progress.rs`：

- `use rusqlite::{params, Connection, OptionalExtension, Row};`
- `save` 的 INSERT/UPDATE 写 `zoom_basis = 2`（新行和新版本保存都是物理基准）。
- 增加：

```rust
/// Load saved progress for display. Legacy rows are converted exactly once
/// from the old logical-pixel basis to the physical-percentage basis.
pub fn restore_for_scale(
    conn: &Connection,
    book_id: i64,
    scale_factor: f64,
) -> AppResult<Option<ReadingProgress>> {
    if !scale_factor.is_finite() || scale_factor <= 0.0 {
        return Err(AppError::Internal(
            "invalid display scale factor for progress restore".into(),
        ));
    }
    let tx = conn.unchecked_transaction()?;
    let stored: Option<(ReadingProgress, i64)> = tx
        .query_row(
            "SELECT book_id, page, zoom, view_mode, updated_at, zoom_basis \
             FROM reading_progress WHERE book_id = ?1",
            params![book_id],
            |row| {
                let mode: String = row.get(3)?;
                Ok((
                    ReadingProgress {
                        book_id: row.get(0)?,
                        page: row.get(1)?,
                        zoom: row.get(2)?,
                        view_mode: ViewMode::from_db_str(&mode)
                            .unwrap_or(ViewMode::Single),
                        updated_at: row.get(4)?,
                    },
                    row.get(5)?,
                ))
            },
        )
        .optional()?;

    let Some((mut progress, basis)) = stored else {
        tx.commit()?;
        return Ok(None);
    };
    if basis == 1 {
        let next = (progress.zoom / scale_factor).clamp(0.1, 4.0);
        tx.execute(
            "UPDATE reading_progress SET zoom = ?1, zoom_basis = 2 \
             WHERE book_id = ?2 AND zoom_basis = 1",
            params![next, book_id],
        )?;
        progress.zoom = next;
    }
    tx.commit()?;
    Ok(Some(progress))
}
```

- [ ] **Step 7: 新增 sentinel 风格的 Rust API**

在 `rust/src/api.rs` 的阅读进度区增加（`get_progress` 保留为原始只读接口并补充“阅读器必须使用 restore_progress”的注释）：

```rust
/// Result of restoring reading progress for the current display scale.
pub struct RestoreProgressResult {
    pub progress: Option<ReadingProgress>,
    pub error: Option<String>,
}

/// Restore saved progress, converting a legacy zoom exactly once by the
/// current display scale factor (`K`).
pub fn restore_progress(book_id: i64, scale_factor: f64) -> RestoreProgressResult {
    let conn = db::db();
    match progress_repo::restore_for_scale(&conn, book_id, scale_factor) {
        Ok(progress) => RestoreProgressResult {
            progress,
            error: None,
        },
        Err(e) => {
            tracing::warn!(?e, "restore_progress failed");
            RestoreProgressResult {
                progress: None,
                error: Some(e.to_string()),
            }
        }
    }
}
```

- [ ] **Step 8: 运行测试并格式化**

```bash
cd rust && cargo fmt && cargo test
```

Expected: all Rust tests pass, including the new progress and v12→v13 tests.

- [ ] **Step 9: 重新生成 FRB 绑定并重建 Flutter 测试用 release 库**

```bash
flutter_rust_bridge_codegen generate
cd rust && cargo build --release
```

检查生成物中出现 `class RestoreProgressResult` 和 `restoreProgress`，再运行 `flutter analyze --no-pub`（应 0 issues）。

- [ ] **Step 10: 提交**

```bash
git add rust/src/db/schema.rs rust/src/db/connection.rs \
  rust/src/db/repository/progress.rs rust/src/models/progress.rs \
  rust/src/api.rs rust/src/frb_generated.rs lib/src/rust
git commit -m "feat(reader): migrate saved zoom to physical DPI basis"
```

---

## Task 2: 显示器指标模型、平台查询与 Linux GDK 方法通道

**Files:**
- Create: `lib/platform/display_metrics.dart`
- Modify: `lib/platform/platform_host.dart`
- Modify: `lib/platform/desktop/desktop_host.dart`
- Modify: `linux/runner/my_application.cc`
- Modify: `pubspec.yaml`、`pubspec.lock`（把已有传递依赖 `screen_retriever` 提升为直接依赖）
- Test: `test/display_metrics_test.dart`

**Interfaces:**
- `MonitorMetrics { id, label, logicalWidth, logicalHeight, physicalWidthMm, physicalHeightMm }`
- `MonitorMetrics.logicalPpi` → `double?`
- `MonitorMetrics.fromPlatformMap(Map<Object?, Object?>) -> MonitorMetrics?`
- `logicalPpiFromMetrics({logicalWidth, logicalHeight, physicalWidthMm, physicalHeightMm})`
- `currentDisplayIndex({windowBounds, displayBounds}) -> int`
- `PlatformHost.currentMonitorMetrics() -> Future<MonitorMetrics?>`
- `PlatformHost.listenForDisplayChanges(VoidCallback onChanged)`
- Linux 通道：`com.zhiyue/display` / `getCurrentMonitorMetrics`。

### Step 1–4: 依赖、模型与测试

- [ ] 在 `pubspec.yaml` 的 Window / desktop 依赖中添加 `screen_retriever: ^0.2.2`，然后执行 `flutter pub get --offline`；确认 `pubspec.lock` 只新增/修改 `screen_retriever` 的直接依赖标记，没有镜像 URL 批量改写。若环境变量导致 URL 被改写，只保留该依赖分类改动，恢复其余锁文件差异。

- [ ] 新建 `test/display_metrics_test.dart`：

```dart
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rbwa/platform/display_metrics.dart';

void main() {
  test('uses the external monitor logical width/height for LPPI', () {
    const m = MonitorMetrics(
      id: 'aoc',
      label: 'AOC Q27G2S',
      logicalWidth: 2560,
      logicalHeight: 1440,
      physicalWidthMm: 600,
      physicalHeightMm: 340,
    );
    expect(m.logicalPpi, closeTo(108.37, 0.1));
    expect(210 / 25.4 * m.logicalPpi!, closeTo(896, 2));
  });

  test('rotation picks the physical width matching the logical width', () {
    const portrait = MonitorMetrics(
      id: 'p',
      logicalWidth: 1280,
      logicalHeight: 2048,
      physicalWidthMm: 330,
      physicalHeightMm: 210,
    );
    expect(portrait.logicalPpi, closeTo(1280 / (210 / 25.4), 0.01));
  });

  test('missing physical dimensions yield no automatic LPPI', () {
    const m = MonitorMetrics(
      id: 'fallback',
      logicalWidth: 1920,
      logicalHeight: 1080,
    );
    expect(m.logicalPpi, isNull);
  });

  test('platform map builds a stable id and label', () {
    final m = MonitorMetrics.fromPlatformMap({
      'logicalWidth': 2560.0,
      'logicalHeight': 1440.0,
      'physicalWidthMm': 600,
      'physicalHeightMm': 340,
      'manufacturer': ' AOC ',
      'model': ' Q27G2S ',
    })!;
    expect(m.id, 'AOC|Q27G2S|340x600');
    expect(m.label, 'AOC Q27G2S');
    expect(m.logicalPpi, closeTo(108.37, 0.1));
  });

  test('window overlap chooses the monitor with the largest intersection', () {
    final index = currentDisplayIndex(
      windowBounds: const Rect.fromLTWH(1800, 100, 800, 600),
      displayBounds: const [
        Rect.fromLTWH(0, 0, 1920, 1080),
        Rect.fromLTWH(1920, 0, 2560, 1440),
      ],
    );
    expect(index, 1);
  });
}
```

- [ ] 运行 `flutter test --no-pub test/display_metrics_test.dart`，确认因文件/类型不存在而失败。

- [ ] 创建 `lib/platform/display_metrics.dart`，实现上述模型与函数。`fromPlatformMap` 至少要求有效逻辑宽高；物理宽高无效时置空；`id` 使用 `manufacturer|model|排序后的毫米尺寸`（缺失毫米用 `no-mm`），缺失厂商/型号时用 `unknown`。

### Step 5–7: PlatformHost、Desktop 查询与事件桥

- [ ] 在 `lib/platform/platform_host.dart` 增加默认方法：

```dart
Future<MonitorMetrics?> currentMonitorMetrics() async => null;
void listenForDisplayChanges(VoidCallback onChanged) {}
```

- [ ] 在 `lib/platform/desktop/desktop_host.dart` 实现：
  - 引入 `dart:async`、`dart:io`、`package:flutter/services.dart`、`package:screen_retriever/screen_retriever.dart`、`display_metrics.dart`。
  - Linux 用 `MethodChannel('com.zhiyue/display')` 调 `getCurrentMonitorMetrics`，把 map 交给 `MonitorMetrics.fromPlatformMap`；捕获 `MissingPluginException`/`PlatformException`/其他异常返回 `null`。
  - 非 Linux 用 `screenRetriever.getAllDisplays()` + `windowManager.getBounds()`，按最大重叠选当前屏幕，返回只有逻辑尺寸（物理尺寸为空）的 `MonitorMetrics`；显示器列表为空或调用失败返回 `null`。
  - `listenForDisplayChanges` 注册一个进程生命周期内的桥接对象：`with WindowListener implements ScreenListener`；`onWindowEvent` 和 `onScreenEvent` 都调用 250ms 去抖后回调。只注册一次；不要启动周期定时器。

- [ ] 在 `lib/features/reader/providers/display_calibration.dart` 完成前的测试中先不使用这些方法；本任务只测试纯函数。

### Step 8: Linux 原生通道

- [ ] 在 `linux/runner/my_application.cc` 的顶部/激活流程加入：
  - 一个 GDK 查询回调：仅处理方法 `getCurrentMonitorMetrics`；用 `gdk_display_get_monitor_at_window`（窗口未 realized 时回退 primary/0）读取 `GdkMonitor`；返回 `logicalWidth`、`logicalHeight`、`physicalWidthMm`、`physicalHeightMm`、`manufacturer`、`model`。没有可用显示器时返回 `null` 成功的 response；未知方法返回 not implemented。
  - 在 `my_application_activate` 创建 `FlView` 后、`fl_register_plugins` 之后注册通道：

```cpp
FlBinaryMessenger* messenger =
    fl_engine_get_binary_messenger(fl_view_get_engine(view));
g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
    messenger, "com.zhiyue/display", FL_METHOD_CODEC(codec));
fl_method_channel_set_method_call_handler(
    channel, display_channel_method_call_cb, window, nullptr);
```

  - 回调按现有插件模式使用 `g_autoptr(FlValue)` + `fl_method_success_response_new` 或 `fl_method_call_respond_not_implemented`。不要重复注册通道。

### Step 9–11: 验证与提交

- [ ] 运行：

```bash
flutter test --no-pub test/display_metrics_test.dart
flutter analyze --no-pub
flutter build linux --release --no-pub
```

Expected: 单元测试通过、analyze 0 issues、Linux runner 编译成功。

- [ ] 检查 `pubspec.lock` 没有不应有的镜像 URL 改动；只提交 `pubspec.yaml` 和必要的直接依赖标记。

- [ ] 提交：

```bash
git add lib/platform/display_metrics.dart lib/platform/platform_host.dart \
  lib/platform/desktop/desktop_host.dart linux/runner/my_application.cc \
  test/display_metrics_test.dart pubspec.yaml pubspec.lock
git commit -m "feat(platform): read current monitor physical DPI on Linux"
```

---

## Task 3: 校准状态、控制器、存储与启动接线

**Files:**
- Create: `lib/features/reader/providers/display_calibration.dart`
- Create: `test/helpers/display_calibration.dart`
- Create: `test/display_calibration_test.dart`
- Modify: `lib/main.dart`

**Interfaces:**

```dart
class DisplayCalibrationState {
  const DisplayCalibrationState({
    this.ready = false,
    this.autoAvailable = false,
    this.baseLppi = kFallbackLogicalPpi,
    this.multiplier = 1.0,
    this.manualOverride = false,
    this.monitorId,
    this.monitorLabel,
  });
  double get lppi => baseLppi * multiplier;
  double get k => lppi / 72.0;
}
```

- `MonitorMetricsSource.current()`；`DisplayCalibrationStore.loadOverrides()/saveOverrides()`。
- `DisplayCalibrationController({required source, required store})`、`ensureReady()`、`initialize()`、`prepareForReader()`、`refreshIfReady()`、`saveManualMultiplier(double)`、`clearManualMultiplier()`、`DisplayCalibrationController.seeded(DisplayCalibrationState)`。
- Providers：`monitorMetricsSourceProvider`、`displayCalibrationStoreProvider`、`displayCalibrationProvider`。
- `SettingsDisplayCalibrationStore` 使用 settings key `reader_display_calibration_v1`。

> **实施后评审补充（2026-12-26）**：`saveManualMultiplier` / `clearManualMultiplier` 的实现返回 `Future<bool>`。覆盖表读取改用严格设置读取 `getSettingStrict`（Rust `GetSettingResult{value,error}`；缺失返回 `null`，读取失败抛错），现有 `getSetting` 保持原语义供其他调用方使用。已保存覆盖表无法确认读取时，save/clear 拒绝写入并返回 `false`，避免用空 map 覆盖整份文档；初始化可由 `ensureReady` 等待，写前重试一次读取。持久化 JSON 仍为 `{"version":1,"overrides":{...}}`。

- [ ] **Step 1: 先把测试用假实现和失败测试写好**

建立 `test/helpers/display_calibration.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/platform/display_metrics.dart';

DisplayCalibrationState readyCalibrationState({
  double k = 1.0,
  String monitorId = 'test-display',
  String monitorLabel = 'Test Display',
}) =>
    DisplayCalibrationState(
      ready: true,
      autoAvailable: true,
      baseLppi: 72.0 * k,
      monitorId: monitorId,
      monitorLabel: monitorLabel,
    );

Override seededDisplayCalibration({double k = 1.0}) =>
    displayCalibrationProvider.overrideWith(
      (ref) =>
          DisplayCalibrationController.seeded(readyCalibrationState(k: k)),
    );

class FakeMonitorMetricsSource implements MonitorMetricsSource {
  FakeMonitorMetricsSource(this.metrics);
  MonitorMetrics? metrics;
  Object? error;
  int calls = 0;

  @override
  Future<MonitorMetrics?> current() async {
    calls++;
    if (error != null) throw error!;
    return metrics;
  }
}

class FakeDisplayCalibrationStore implements DisplayCalibrationStore {
  FakeDisplayCalibrationStore([Map<String, double>? overrides])
      : overrides = {...?overrides};
  Map<String, double> overrides;
  int saves = 0;

  @override
  Future<Map<String, double>> loadOverrides() async => {...overrides};

  @override
  Future<void> saveOverrides(Map<String, double> value) async {
    overrides = {...value};
    saves++;
  }
}
```

再写 `test/display_calibration_test.dart`，覆盖：

```dart
test('initializes from automatic DPI and falls back to 96', () async {
  final source = FakeMonitorMetricsSource(const MonitorMetrics(
    id: 'aoc', logicalWidth: 2560, logicalHeight: 1440,
    physicalWidthMm: 600, physicalHeightMm: 340,
  ));
  final store = FakeDisplayCalibrationStore();
  final c = DisplayCalibrationController(source: source, store: store);
  await c.initialize();
  expect(c.state.ready, isTrue);
  expect(c.state.autoAvailable, isTrue);
  expect(c.state.baseLppi, closeTo(108.37, 0.1));
  expect(c.state.manualOverride, isFalse);

  source.metrics = null;
  final fallback = DisplayCalibrationController(source: source, store: store);
  await fallback.initialize();
  expect(fallback.state.baseLppi, 96);
  expect(fallback.state.autoAvailable, isFalse);
});

test('loads and applies per-monitor overrides', () async {
  final a = const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440);
  final b = const MonitorMetrics(id: 'b', logicalWidth: 2048, logicalHeight: 1280);
  final source = FakeMonitorMetricsSource(a);
  final store = FakeDisplayCalibrationStore({'a': 1.02, 'b': 0.98});
  final c = DisplayCalibrationController(source: source, store: store);
  await c.initialize();
  expect(c.state.manualOverride, isTrue);
  expect(c.state.multiplier, 1.02);
  source.metrics = b;
  await c.prepareForReader();
  expect(c.state.monitorId, 'b');
  expect(c.state.multiplier, 0.98);
});

test('saves and clears the manual multiplier', () async {
  final source = FakeMonitorMetricsSource(
    const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
  );
  final store = FakeDisplayCalibrationStore();
  final c = DisplayCalibrationController(source: source, store: store);
  await c.initialize();
  await c.saveManualMultiplier(1.005);
  expect(store.overrides['a'], 1.005);
  expect(c.state.manualOverride, isTrue);
  await c.clearManualMultiplier();
  expect(store.overrides.containsKey('a'), isFalse);
  expect(c.state.manualOverride, isFalse);
  expect(c.state.multiplier, 1.0);
});

test('a failed refresh keeps the last known calibration', () async {
  final source = FakeMonitorMetricsSource(
    const MonitorMetrics(id: 'a', logicalWidth: 2560, logicalHeight: 1440),
  );
  final c = DisplayCalibrationController(
    source: source, store: FakeDisplayCalibrationStore(),
  );
  await c.initialize();
  final before = c.state.k;
  source.error = StateError('display query failed');
  await c.refreshIfReady();
  expect(c.state.k, before);
});
```

再加存储 JSON 测试：用 `FakeSettings` 和 `SettingsDisplayCalibrationStore` 验证合法映射往返、损坏 JSON 回退为空、非正/非有限值被忽略。

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test --no-pub test/display_calibration_test.dart
```

Expected: `display_calibration.dart` 不存在/controller 类型不存在。

- [ ] **Step 3: 实现 `display_calibration.dart`**

关键实现：

```dart
class DisplayCalibrationController extends StateNotifier<DisplayCalibrationState> {
  DisplayCalibrationController({
    required MonitorMetricsSource source,
    required DisplayCalibrationStore store,
  })  : _source = source,
        _store = store,
        super(const DisplayCalibrationState());

  DisplayCalibrationController.seeded(DisplayCalibrationState state)
      : _source = null,
        _store = null,
        super(state);

  final MonitorMetricsSource? _source;
  final DisplayCalibrationStore? _store;
  Future<void>? _initialization;
  Map<String, double> _overrides = const {};

  Future<void> ensureReady() {
    if (state.ready) return Future.value();
    final source = _source;
    if (source == null) return Future.value();
    return _initialization ??= _initialize();
  }

  Future<void> initialize() => ensureReady();

  Future<void> prepareForReader() async {
    if (!state.ready) {
      await ensureReady();
      return;
    }
    await refreshIfReady();
  }

  Future<void> refreshIfReady() async {
    final source = _source;
    if (!state.ready || source == null) return;
    final MonitorMetrics? metrics;
    try {
      metrics = await source.current().timeout(const Duration(milliseconds: 700));
    } catch (_) {
      return;
    }
    if (metrics == null) return;
    state = _stateFor(metrics);
  }

  Future<void> saveManualMultiplier(double multiplier) async {
    if (!multiplier.isFinite || multiplier <= 0) return;
    final id = state.monitorId ?? 'default';
    _overrides = {..._overrides, id: multiplier};
    await _persist();
    state = state.copyWith(multiplier: multiplier, manualOverride: true);
  }

  Future<void> clearManualMultiplier() async {
    final id = state.monitorId ?? 'default';
    _overrides = {..._overrides}..remove(id);
    await _persist();
    state = state.copyWith(multiplier: 1.0, manualOverride: false);
  }

  Future<void> _initialize() async {
    try {
      _overrides = await _store?.loadOverrides() ?? const {};
    } catch (_) {
      _overrides = const {};
    }
    MonitorMetrics? metrics;
    try {
      metrics = await _source!.current().timeout(const Duration(milliseconds: 700));
    } catch (_) {
      metrics = null;
    }
    state = _stateFor(metrics);
  }

  Future<void> _persist() async {
    try {
      await _store?.saveOverrides(_overrides);
    } catch (_) {
      // In-memory calibration still applies.
    }
  }

  DisplayCalibrationState _stateFor(MonitorMetrics? metrics) {
    final id = (metrics?.id.isNotEmpty ?? false) ? metrics!.id : 'default';
    final autoPpi = metrics?.logicalPpi;
    final base = autoPpi ?? kFallbackLogicalPpi;
    return DisplayCalibrationState(
      ready: true,
      autoAvailable: autoPpi != null,
      baseLppi: base,
      multiplier: _overrides[id] ?? 1.0,
      manualOverride: _overrides.containsKey(id),
      monitorId: id,
      monitorLabel: metrics?.label,
    );
  }
}
```

`DisplayCalibrationState.copyWith` 至少支持 `multiplier` 和 `manualOverride`，其余字段保持不变。实现 `SettingsDisplayCalibrationStore` 读写 JSON（版本 1、`overrides` 映射）；实现 `PlatformMonitorMetricsSource` 调 `PlatformHost.current.currentMonitorMetrics()`；创建三个 provider。`SettingsDisplayCalibrationStore` 需过滤非正、非有限及非数值的 multiplier。

- [ ] **Step 4: 接入启动**

`lib/main.dart`：在文件顶部增加 `import 'dart:async';` 和
`import 'package:rbwa/features/reader/providers/display_calibration.dart';`。
在已有的 `final container = ProviderContainer();` 之后、`runApp` 之前加入：

```dart
unawaited(container.read(displayCalibrationProvider.notifier).initialize());
host.listenForDisplayChanges(() {
  unawaited(
    container.read(displayCalibrationProvider.notifier).refreshIfReady(),
  );
});
```

保留原有 `host.attachLifecycle(container);` 调用。

- [ ] **Step 5: 验证与提交**

```bash
flutter test --no-pub test/display_calibration_test.dart
flutter analyze --no-pub
```

Expected: 新测试通过、analyze 0 issues。

```bash
git add lib/features/reader/providers/display_calibration.dart \
  lib/main.dart test/helpers/display_calibration.dart \
  test/display_calibration_test.dart
git commit -m "feat(reader): add per-monitor physical DPI calibration controller"
```

---

## Task 4: 新的 100% 基准、缩放范围与旧书迁移调用

**Files:**
- Create: `lib/features/reader/zoom_levels.dart`
- Modify: `lib/features/reader/providers/viewer_provider.dart`
- Modify: `lib/data/repositories/reader_repository.dart`
- Modify: `lib/features/reader/reader_page.dart`
- Modify: `lib/features/annotation/widgets/selection_layer.dart`
- Modify: `lib/features/reader/widgets/reader_toolbar.dart`
- Modify: `test/helpers/fake_reader_repo.dart`
- Modify: `test/viewer_provider_test.dart`、`test/scan_open_middle_test.dart`（以及其它显式假设默认 120%/旧 30–400 范围的测试）

**Interfaces:**
- `kMinReaderZoom = 0.1`, `kMaxReaderZoom = 4.0`, `kDefaultReaderZoom = 1.0`, `kReaderZoomStep = 0.1`, `kDoubleTapReaderZoom = 2.0`
- `doubleTapReaderZoom(double current)` → `current > 1.5 ? 1.0 : 2.0`
- `ReaderRepository.restoreProgress(int bookId, double scaleFactor) -> Future<rust.RestoreProgressResult>`

- [ ] **Step 1: 更新 fake 与失败测试**

`test/helpers/fake_reader_repo.dart` 增加：

```dart
rust.RestoreProgressResult? restoreResult;
final restoreCalls = <({int bookId, double scaleFactor})>[];

@override
Future<rust.RestoreProgressResult> restoreProgress(
  int bookId,
  double scaleFactor,
) async {
  restoreCalls.add((bookId: bookId, scaleFactor: scaleFactor));
  return restoreResult ??
      rust.RestoreProgressResult(progress: progress, error: null);
}
```

`test/viewer_provider_test.dart` 的每个 `ProviderContainer` override 加上
`seededDisplayCalibration(k: 1.0)`（或测试专用的 K），并加测试：

```dart
test('new books default to 100% and reset returns to 100%', () {
  final container = ProviderContainer(
    overrides: [seededDisplayCalibration()],
  );
  addTearDown(container.dispose);
  final n = container.read(viewerProvider.notifier);
  expect(const ViewerState().zoom, 1.0);
  n.setZoom(2.4);
  n.resetZoom();
  expect(container.read(viewerProvider).zoom, 1.0);
});

test('zoom is clamped to 10%–400%', () {
  final container = ProviderContainer(
    overrides: [seededDisplayCalibration()],
  );
  addTearDown(container.dispose);
  final n = container.read(viewerProvider.notifier);
  n.setZoom(0.01);
  expect(container.read(viewerProvider).zoom, 0.1);
  n.setZoom(99);
  expect(container.read(viewerProvider).zoom, 4.0);
});

test('openBook passes the current effective K to restoreProgress', () async {
  final reader = _reader();
  final container = ProviderContainer(overrides: [
    readerRepositoryProvider.overrideWithValue(reader),
    libraryRepositoryProvider
        .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
    seededDisplayCalibration(k: 1.5),
  ]);
  addTearDown(container.dispose);
  await container.read(viewerProvider.notifier).openBook(1);
  expect(reader.restoreCalls.single.scaleFactor, closeTo(1.5, 1e-9));
});

test('a progress restore error aborts opening', () async {
  final reader = _reader()
    ..restoreResult = const rust.RestoreProgressResult(
      progress: null,
      error: 'boom',
    );
  final container = ProviderContainer(overrides: [
    readerRepositoryProvider.overrideWithValue(reader),
    libraryRepositoryProvider
        .overrideWithValue(FakeLibraryRepository(book: _book(BookType.pdf))),
    seededDisplayCalibration(k: 1.5),
  ]);
  addTearDown(container.dispose);
  await container.read(viewerProvider.notifier).openBook(1);
  expect(container.read(viewerProvider).error, contains('恢复阅读进度失败'));
});
```

`test/scan_open_middle_test.dart` 的两个 `ProviderScope` 加 `seededDisplayCalibration(k: 1.0)`，并让 `_FakeOpenRepo` 实现 `restoreProgress` 返回其 `ReadingProgress`。

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test --no-pub test/viewer_provider_test.dart test/scan_open_middle_test.dart
```

Expected: 缺少新方法/常量/provider。

- [ ] **Step 3: 添加缩放常量与双击工具**

新建 `lib/features/reader/zoom_levels.dart`，包含上述常量与 `doubleTapReaderZoom`。两个双击入口（`reader_page.dart`、`selection_layer.dart`）都调用它；工具栏“恢复缩放”tooltip 改为 `恢复到 100%（实际大小）`。

- [ ] **Step 4: Viewer 和 Repository 接入迁移**

`ReaderRepository`：

```dart
/// Restore saved progress for the current display scale, converting a
/// legacy zoom value once. The reader must never use getProgress for zoom.
Future<rust.RestoreProgressResult> restoreProgress(
  int bookId,
  double scaleFactor,
) =>
    rust.restoreProgress(bookId: bookId, scaleFactor: scaleFactor);
```

`ViewerState` 默认 zoom、`resetZoom`、`setZoom` 使用新常量和 0.1–4.0。
`openBook` 在打开文档后、读取进度前：

```dart
final calibration = ref.read(displayCalibrationProvider.notifier);
await calibration.prepareForReader();
if (seq != _openSeq) return;
final restored = await _readerRepo.restoreProgress(
  bookId,
  ref.read(displayCalibrationProvider).k,
);
if (seq != _openSeq) return;
if (restored.error != null) {
  state = ViewerState(
    book: book,
    pageCount: pageCount,
    loading: false,
    error: '恢复阅读进度失败：${restored.error}',
  );
  return;
}
final progress = restored.progress;
```

随后用 `progress?.zoom ?? kDefaultReaderZoom`。

- [ ] **Step 5: 运行测试、清理所有旧基准假设**

```bash
flutter test --no-pub test/viewer_provider_test.dart \
  test/scan_open_middle_test.dart test/reader_toolbar_test.dart
flutter analyze --no-pub
```

Expected: 通过。若有其它测试依赖默认 120%/旧范围，逐个改成新语义；不得用放宽断言掩盖行为回归。

- [ ] **Step 6: 提交**

```bash
git add lib/features/reader/zoom_levels.dart \
  lib/features/reader/providers/viewer_provider.dart \
  lib/data/repositories/reader_repository.dart \
  lib/features/reader/reader_page.dart \
  lib/features/annotation/widgets/selection_layer.dart \
  lib/features/reader/widgets/reader_toolbar.dart \
  test/helpers/fake_reader_repo.dart test/viewer_provider_test.dart \
  test/scan_open_middle_test.dart
git add test
git commit -m "feat(reader): make 100% the physical default zoom"
```

---

## Task 5: 渲染缓存上限与显示倍率 provider

**Files:**
- Create: `lib/features/reader/providers/reader_scale.dart`
- Modify: `lib/features/reader/providers/bitmap_cache.dart`
- Test: `test/render_tuning_test.dart`、`test/reader_scale_test.dart`

**Interfaces:**
- `readerDisplayScaleProvider -> double` = `viewer.zoom × displayCalibration.k`
- `readerMaxRenderScaleProvider -> double` = `kMaxReaderZoom × displayCalibration.k`
- `BitmapCache.quantizeZoom(double zoom, {double maxZoom = 4.0})`
- `BitmapCache.getOrFetch({required int bookId, required int page, required double zoom, required double dpiScale, double maxZoom = 4.0, int priority = 1})`
- cache key now includes `dpiScale`.

- [ ] **Step 1: 写失败测试**

`test/reader_scale_test.dart`：

```dart
test('display scale couples user zoom with the monitor K', () {
  final container = ProviderContainer(overrides: [
    seededViewer(const ViewerState(zoom: 1.5, loading: false)),
    seededDisplayCalibration(k: 2.0),
  ]);
  addTearDown(container.dispose);
  expect(container.read(readerDisplayScaleProvider), 3.0);
  expect(container.read(readerMaxRenderScaleProvider), 8.0);
  container.read(viewerProvider.notifier).setZoom(2.0);
  expect(container.read(readerDisplayScaleProvider), 4.0);
});
```

`test/render_tuning_test.dart` 加：

```dart
test('dynamic max lets physical zoom 400% use internal scale 4K', () {
  expect(BitmapCache.quantizeZoom(4.6, maxZoom: 6.0), 5.0);
  expect(BitmapCache.quantizeZoom(9.0, maxZoom: 6.0), 6.0);
});
```

- [ ] **Step 2: 运行确认失败**

```bash
flutter test --no-pub test/reader_scale_test.dart test/render_tuning_test.dart
```

- [ ] **Step 3: 实现与验证**

- 新建 `reader_scale.dart` 暴露上面两个 provider（导入 viewer、display_calibration、zoom_levels）。
- 修改 `BitmapCache`：`_CacheKey` 增加 `dpiScale`；`getOrFetch` 把 `dpiScale` 放入 key；量化和取缓存时都使用传入 `maxZoom`。保留 0.5 档、下限 0.5、默认上限 4.0 和所有预算常量。
- 检查现有页面调用者仍可编译（默认参数）；页面层在 Task 6 传入真实上限。

```bash
flutter test --no-pub test/render_tuning_test.dart test/reader_scale_test.dart \
  test/page_cache_test.dart
```

- [ ] **Step 4: 提交**

```bash
git add lib/features/reader/providers/reader_scale.dart \
  lib/features/reader/providers/bitmap_cache.dart \
  test/render_tuning_test.dart test/reader_scale_test.dart
git commit -m "feat(reader): scale render cache tiers with physical DPI"
```

---

## Task 6: 页面几何、对照 pane 与换屏重算改用 displayScale

**Files:**
- Modify: `lib/features/reader/widgets/pdf_page_scroll.dart`
- Modify: `lib/features/bilingual/widgets/translated_pane.dart`
- Modify: `test/pdf_scroll_test.dart`、`test/reader_chrome_skin_test.dart`、`test/reader_dock_integration_test.dart`、`test/bilingual_test.dart`（按需）

**Interfaces:**
- 所有页面几何字段改名为 `displayScale`，并传递 `maxRenderScale`。
- `_readerGeometryProvider`（页面文件内）监听 `(bookId, displayScale, mode)`，换屏缩放变化走与 zoom 相同的对齐路径。
- 页面渲染、占位、对齐、`_maybeSharpen` 均使用内部倍率；不得再读取 `viewer.zoom` 作为显示倍率。

- [ ] **Step 1: 更新测试基础设施**

- `test/pdf_scroll_test.dart` 的 `_app` / `_appMid` 及 `test/reader_chrome_skin_test.dart` 的 PdfPageScroll 调用处加 `seededDisplayCalibration(k: 1.0)`；`test/scan_open_middle_test.dart` 已在 Task 4 加；`test/reader_dock_integration_test.dart` 也加。
- 在 `pdf_scroll_test.dart` 的假 repo 增加 `renderedZooms` 记录，并增加两个测试：
  1. `K = 2.0`、用户 zoom 1.0 时，页面首次渲染请求的 zoom 是 2.0（物理倍率参与缓存/渲染）。
  2. 已经有 physical height 后，调用 `container.read(displayCalibrationProvider.notifier).saveManualMultiplier(2.0)` 改变 K，页面仍停在当前页，且不抛异常。
- 在 `test/bilingual_test.dart` 中凡会渲染真实翻译页/断言页面高度的 ProviderScope 加 `seededDisplayCalibration(k: 1.0)`。

- [ ] **Step 2: 运行并确认当前测试使用旧几何**

```bash
flutter test --no-pub test/pdf_scroll_test.dart
```

Expected: 新增 K=2 测试失败（仍然按 zoom=1 渲染）。

- [ ] **Step 3: 修改 BitmapCache 调用与页面几何**

在 `pdf_page_scroll.dart`：

1. 顶层 build 读取 `displayScale = ref.watch(readerDisplayScaleProvider)`、`maxRenderScale = ref.watch(readerMaxRenderScaleProvider)`；替换所有 `state.zoom` 几何用法；`effectiveRenderDpi(dpr, displayScale)`。
2. `_SingleScroll`、`_DoubleScroll`、`_DoublePageFlip`、`_PageItem` 的 `zoom` 字段改名为 `displayScale`，并增加 `maxRenderScale`。
3. `_PageItem` 的量化、`getOrFetch`、`_maybeSharpen` 最大档全部传 `maxRenderScale`；缓存/渲染几何使用 Rust 返回的真实 `pageWidth` / `pageHeight`，位图像素尺寸只影响清晰度（40 MP 上限不改变页面显示尺寸）。
4. 用 `_readerGeometryProvider` 替换原先只听 `(bookId, zoom, mode)` 的 `_realignSub`；在回调中使用 `next.scale`。`_pageHeightSub`、`_currentStride` 等都改读/接收 `displayScale`。保留同时监听 pageHeight 的现有逻辑。
5. `pageHeightProvider` 初始值不要再用 `800 / 1.2`；使用 A4 物理高度约 `841.89`。其他 1.2 基准默认值一并去掉。
6. 输入滚动/对齐计算全部以 `displayScale` 为准，点击/捏合仍修改 ViewerState 的物理 zoom。

`translated_pane.dart` 的 `displayH` 改为 `ref.watch(pageHeightProvider) * ref.watch(readerDisplayScaleProvider)`，移除 `.clamp(0.3, 4.0)`。

- [ ] **Step 4: 运行测试与回归**

```bash
flutter test --no-pub test/pdf_scroll_test.dart test/reader_chrome_skin_test.dart \
  test/scan_open_middle_test.dart test/reader_dock_integration_test.dart \
  test/bilingual_test.dart
flutter analyze --no-pub
```

Expected: 全部通过；新增 K=2、换 K 保持页测试通过。

- [ ] **Step 5: 提交**

```bash
git add lib/features/reader/widgets/pdf_page_scroll.dart \
  lib/features/bilingual/widgets/translated_pane.dart \
  test/pdf_scroll_test.dart test/reader_chrome_skin_test.dart \
  test/reader_dock_integration_test.dart test/bilingual_test.dart
git commit -m "feat(reader): render pages at calibrated physical scale"
```

---

## Task 7: 设置入口与 A4 校准界面

**Files:**
- Create: `lib/features/settings/widgets/display_calibration_row.dart`
- Create: `lib/features/settings/widgets/display_calibration_page.dart`
- Modify: `lib/features/settings/widgets/reader_section.dart`
- Test: `test/display_calibration_page_test.dart`

**Interfaces:**
- `DisplayCalibrationRow`（ConsumerWidget）：显示校准状态并提供“校准…”按钮。
- `DisplayCalibrationPage`（ConsumerStatefulWidget）：A4 210 mm 参考线、±0.5% 调整、滑块/恢复自动/保存/取消。
- 控件键：`Key('a4-reference-line')`、`Key('calibration-wider')`、`Key('calibration-narrower')`、`Key('calibration-auto')`、`Key('calibration-save')`、`Key('calibration-cancel')`。

> **实施后评审补充（2026-12-26）**：保存 / 恢复自动会得到 `Future<bool>`；页面必须检查返回值，失败时留在校准页并显示「校准未能保存，请重试」，不得当作已保存而 pop。`false` 覆盖无效值、覆盖表不可读和写入失败。

- [ ] **Step 1: 写失败测试**

`test/display_calibration_page_test.dart` 先定义测试：

```dart
testWidgets('A4 reference line uses 210 mm at the current PPI and adjusts', (tester) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [seededDisplayCalibration(k: 1.0)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const DisplayCalibrationPage(),
          )),
          child: const Text('open calibration'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open calibration'));
  await tester.pumpAndSettle();

  final before = tester.getSize(find.byKey(const Key('a4-reference-line'))).width;
  expect(before, closeTo(210 / 25.4 * 72, 0.1));
  await tester.tap(find.byKey(const Key('calibration-wider')));
  await tester.pump();
  final after = tester.getSize(find.byKey(const Key('a4-reference-line'))).width;
  expect(after, closeTo(before * 1.005, 0.1));

  await tester.tap(find.byKey(const Key('calibration-cancel')));
  await tester.pumpAndSettle();
  expect(container.read(displayCalibrationProvider).manualOverride, isFalse);
});
```

再写一个保存/恢复自动路径的测试：以 fake store + initialized controller（或 seeded controller）打开页面，tap wider，保存后状态 `manualOverride == true` 且 multiplier ≈1.005；重新打开并 tap `calibration-auto`、保存后 override 被清除。测试中把页面作为路由 push 进去，保存后验证返回了父页面。

- [ ] **Step 2: 运行确认失败**

```bash
flutter test --no-pub test/display_calibration_page_test.dart
```

- [ ] **Step 3: 实现设置行**

`DisplayCalibrationRow`：

- 用 `SettingsControlRow`，title 为 `实际大小校准`，说明 `100% 按当前屏幕显示实际纸张大小（A4 约 210×297 mm）`。
- 用 `calibrationStatusLabel(state)` 生成状态：
  - 未 ready：`正在检测当前屏幕…`
  - 自动/手动可用：`<显示器或当前屏幕> · 自动/手动 ≈N PPI`
  - 无自动数据且无手动：`未识别物理尺寸 · 按 96 PPI 估算`
- 子控件用 `Wrap` 放状态文本和 `OutlinedButton.icon`（文字 `校准…`），避免窄窗溢出。
- 点击按钮时先捕获 `Navigator.of(context)`，尝试 `windowManager.isFullScreen()` + `setFullScreen(true)`，再 push `DisplayCalibrationPage`；`finally` 恢复原全屏状态；所有 window_manager 异常捕获忽略。

`ReaderSection` 的 `children` 加入 `const DisplayCalibrationRow()`（放在目录默认展开之后、OCR 之前或相近位置），并在 `initState` post-frame 里：

```dart
unawaited(ref.read(displayCalibrationProvider.notifier).refreshIfReady());
```

- [ ] **Step 4: 实现校准页**

`DisplayCalibrationPage`：

- `ConsumerStatefulWidget`；`initState` 从当前 state 取 `baseLppi`/`multiplier`/`manualOverride` 初始化本地 `_multiplier` 和 `_useAuto`。
- 页面使用 `Scaffold`；内容用 `SingleChildScrollView`，居中。顶部标题 `实际大小校准`，副说明。
- 参考线：

```dart
SizedBox(
  key: const Key('a4-reference-line'),
  width: 210 / 25.4 * baseLppi * _multiplier,
  height: 64,
  child: const _A4ReferenceLineMarker(),
)
```

  `_A4ReferenceLineMarker` 用主色画一条水平线、两端各一条竖直刻线；下方写
  `A4 宽度 210 mm` 和 `当前有效约 N PPI`。
- 调整：
  - `calibration-narrower` / `calibration-wider` 每次 `_multiplier *= 0.995` / `1.005`，设置 `_useAuto = false`；使用与 slider 相同的有限范围（例如 0.5–4.0）夹取。
  - 一个 `Slider` 粗调，onChanged 同样把 `_useAuto` 置 false。
  - `calibration-auto` 设 `_multiplier = 1.0; _useAuto = true`。
- 底部：`calibration-cancel` 直接 pop（不改状态）；`calibration-save` 调 controller：

```dart
final controller = ref.read(displayCalibrationProvider.notifier);
if (_useAuto) {
  await controller.clearManualMultiplier();
} else {
  await controller.saveManualMultiplier(_multiplier);
}
if (!mounted) return;
Navigator.of(context).pop();
```

- 页面不直接调用 window_manager；窗口全屏由设置行负责。保存后 `displayCalibrationProvider` 更新，所有未来的显示计算使用新值。

- [ ] **Step 5: 测试、analyze 与提交**

```bash
flutter test --no-pub test/display_calibration_page_test.dart \
  test/settings_layout_test.dart test/ai_ui_test.dart \
  test/settings_reading_theme_test.dart
flutter analyze --no-pub
```

Expected: UI 测试通过。注意 SettingsPage 的现有测试不初始化校准控制器，`refreshIfReady` 应为 no-op（state.ready=false），不得触发平台通道。

```bash
git add lib/features/settings/widgets/display_calibration_row.dart \
  lib/features/settings/widgets/display_calibration_page.dart \
  lib/features/settings/widgets/reader_section.dart \
  test/display_calibration_page_test.dart
git commit -m "feat(settings): add physical-size calibration UI"
```

---

## Task 8: 文档、完整验证与最终构建

**Files:**
- Modify: `docs/FEATURES.md`、`docs/PRODUCT.md`、`docs/DATA_MODEL.md`、`docs/DEVELOPMENT.md`
- No new product code; fix any issues found.

- [ ] **Step 1: 更新文档**

- `docs/FEATURES.md` §3.2：默认改为 100%、范围 10%–400%、100% 按屏幕物理 DPI 显示实际纸张大小；增加实际大小校准（自动 + 每屏手动微调）；注明旧书观感保留和换屏行为。
- `docs/PRODUCT.md`：在功能总览/阅读器段落写明 100%/默认/恢复的物理语义和校准入口。
- `docs/DATA_MODEL.md`：`SCHEMA_VERSION` 更新为 13；`reading_progress` 表加 `zoom_basis`，`zoom` 默认 1.0/物理百分比；迁移链补 v12→v13。不必重写与本次无关的历史章节。
- `docs/DEVELOPMENT.md`：当前 schema 版本参考改为 13；若新增排障说明，记下 Linux GDK 方法通道和 `screen_retriever` 直接依赖即可。

- [ ] **Step 2: 完整测试与静态检查**

```bash
cd rust && cargo fmt --check && cargo test && cargo build --release
cd ..
flutter analyze --no-pub
flutter test --no-pub
```

Expected: Rust 全部通过、analyze 0 issues、Flutter 全部通过。若 Rust codegen/生成哈希导致 Flutter 测试失败，先确认 `rust/target/release/librbwa_core.so` 已重建，再检查生成物是否最新。

- [ ] **Step 3: 手动/构建验证**

- 在自己的两块屏幕上检查：新书 100% 的 A4 宽度约 210 mm；自动值偏差时用手动校准；切换屏幕后同书同百分比物理尺寸一致、页码不跳；旧书 240% 首次打开换算后观感与升级前相同。
- 构建新的 Linux release bundle；如环境具备 `engine-dev/retainpdf`，执行 `bash scripts/build_retain_bundle.sh 1.1.0` 更新 `dist/ZhiYue-1.1.0-retainpdf-x86_64.AppImage`。这一步可能重写 `pubspec.lock`（镜像 URL）；构建后检查并恢复与本次无关的锁文件变化。
- 不要提交 `dist/`、`build/`、截图、`.packaging/` 或 `pubspec.lock` 的镜像改写。

- [ ] **Step 4: 最终提交与审查**

```bash
git status --short
git diff --check
git add docs/FEATURES.md docs/PRODUCT.md docs/DATA_MODEL.md docs/DEVELOPMENT.md
git commit -m "docs(reader): document physical DPI zoom baseline"
```

- [ ] 若最终验证阶段发现并修复了代码问题，单独小提交，不得混入无关格式/依赖改动。最终由审查者对照本规格与设计文档检查全部验收标准。
