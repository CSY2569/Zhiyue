# Tablet UI Code Cleanup Implementation Plan

> **Status (2026-12-27):** implemented on `main` (`7fc61de`), synced to
> `android` (`a5802b7`); behavior unchanged, main 714 / android 733 tests pass.
>
> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove redundancy and slim structure introduced by the tablet desktop-style floating UI round, without changing any observable behavior.

**Architecture:** Keep all behavior identical; consolidate duplicated predicates / widget frames / glass branches onto single sources, and move the tablet-only layout + floating-panel composition out of the 1287-line `reader_page.dart` into a focused `tablet_reader_layout.dart`. Existing widget tests are the safety net.

**Tech Stack:** Flutter / Riverpod / Material; `flutter analyze` + `flutter test`.

## Global Constraints

- No behavior change: phone, desktop and tablet layouts, auto-hide timing, panel mutual exclusion, scrim, insets and animations stay as delivered.
- Do not touch Rust, dependencies, phone chrome, or Android native channels.
- Keep test-visible keys/types: `tablet-reader-chrome`, `tablet-reader-chrome-overlay`, `overlay-panel`, `reader-toolbar`, `TabletReaderChrome`, `OverlayPanel`, `ReaderDockPanel`, `TabletTitleBarRow`.
- `main` gates: analyze 0 + full Flutter suite; then sync `android` and repeat; rebuild APK + AppImage.
- Discard `pubspec.lock` mirror churn after every build/test (`git restore pubspec.lock`).

---

### Task 1: Unify layout predicates on PlatformHost

**Files:**
- Modify: `lib/features/reader/reader_page.dart` (`_compactPhone`, `_isTabletLayoutNow`)
- Modify: `lib/features/settings/widgets/reader_section.dart` (tablet predicate + drop unused import)

**Change:** replace hand-written `touch && isCompactWidth(...)` / `touch && !isCompactWidth(...)` with `PlatformHost.current.phoneLayout(width)` / `tabletLayout(width)`.

- [ ] Replace `_compactPhone` body with `PlatformHost.current.phoneLayout(MediaQuery.sizeOf(context).width)`.
- [ ] Replace `_isTabletLayoutNow` body with `PlatformHost.current.tabletLayout(MediaQuery.sizeOf(context).width)`.
- [ ] In `reader_section.dart` use `PlatformHost.current.tabletLayout(MediaQuery.sizeOf(context).width)`; remove now-unused `layout_breakpoints.dart` import.
- [ ] Verify: `flutter analyze --no-pub` + `flutter test --no-pub test/tablet_reader_test.dart test/reader_chrome_autohide_test.dart test/platform_host_test.dart`.

### Task 2: Collapse OverlayPanel glass branches

**Files:**
- Modify: `lib/features/reader/widgets/overlay_panel.dart`

**Change:** the `floating` and `spec?.glass != null` branches both return an `AppGlassSurface` wrapping `Material(transparency, body)`; merge into one call with computed radius/border/shadow.

- [ ] Replace the two branches with:
```dart
if (floating || spec?.glass != null) {
  return AppGlassSurface(
    key: const Key('overlay-panel'),
    layer: AppGlassLayer.shell,
    radius: floating ? spec?.panelRadius : 0,
    blur: true,
    border: floating,
    shadow: floating,
    child: Material(type: MaterialType.transparency, child: body),
  );
}
return Container(
  key: const Key('overlay-panel'),
  decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerLow),
  child: body,
);
```
- [ ] Verify: analyze + `test/tablet_reader_test.dart` + `test/reader_touch_layout_test.dart`.

### Task 3 + 4 + 5: Extract tablet layout, drop transition wrapper, share panel frame

**Files:**
- Create: `lib/features/reader/widgets/tablet_reader_layout.dart`
- Modify: `lib/features/reader/reader_page.dart` (remove `_TabletPanelSide`, `_TabletPanelTransition`, `_buildTabletLayout`, `_buildTabletPanelLayer`, `_sidebarTitle`; call the new widget; prune imports)

**Change:** a `TabletReaderLayout` ConsumerWidget owns the tablet composition (floating vs docked chrome, scrim + one floating panel). It reads viewer/ai/translation/autohide/mark/panelLayout itself and receives the chrome visibility listenable + callbacks + content/sidebar builders from the page. The left/right panel frames collapse into one `_panelFrame` helper; slide edge derives from the panel key via `KeyedSubtree` (no wrapper class / enum).

- [ ] Create `tablet_reader_layout.dart` with `TabletReaderLayout`, `_panelFrame`, `_sidebarTitle`, and keys `_kAiPanelKey = ValueKey('tablet-ai')`, `_kNonePanelKey = ValueKey('tablet-panel-none')`; left key `ValueKey('tablet-left-${type.name}')`.
- [ ] `transitionBuilder` uses `final right = child.key == _kAiPanelKey;` to pick `Offset(0.08,0)` vs `Offset(-0.08,0)`.
- [ ] In `reader_page.dart` tablet branch return `TabletReaderLayout(chromeVisible: _tabletChromeVisible, onHide: _hideTabletChrome, onBack: ..., onPointerDown: _onTabletPointerDown, onPointerUp: _onTabletPointerUp, buildContent: _buildContent, buildSplitContent: _buildSplitContent, buildSidebar: _buildSidebar)`.
- [ ] Remove `app_glass_surface.dart` and `tablet_reader_chrome.dart` imports from `reader_page.dart`; add `tablet_reader_layout.dart`.
- [ ] Verify: analyze + `test/tablet_reader_test.dart` + `test/tablet_reader_chrome_widget_test.dart` (panel dx=12, mutual exclusion, chrome overlay key, 300ms motion).

### Task 6: Dedup title-bar leading button and toolbar zoom label

**Files:**
- Modify: `lib/features/shell/app_title_bar.dart`
- Modify: `lib/features/reader/widgets/reader_toolbar.dart`

- [ ] Add `Widget? _leadingButton(BuildContext)` returning back / menu / null; touch row uses it; desktop uses `_leadingButton(context) ?? const SizedBox(width: 8)`.
- [ ] In `reader_toolbar.dart` build the zoom `Text` once (`zoomLabel`) and reuse in both tap / non-tap branches.
- [ ] Verify: analyze + `test/tablet_title_bar_test.dart` + `test/tablet_reader_test.dart`.

### Task 7: Gates, sync, rebuild, record

- [ ] `main`: `flutter analyze --no-pub` 0; full `flutter test --no-pub` pass; `git restore pubspec.lock`.
- [ ] Commit cleanup on `main`.
- [ ] `scripts/sync-from-main.sh main` in `build/android-wt`; analyze + full test; restore lock.
- [ ] Rebuild release APK + AppImage; verify signatures/alignment/contents; copy to both `dist/`.
- [ ] Record hashes + summary in the design spec §13 / progress ledger; commit docs; sync docs to android.
