# Tablet Desktop-Style Floating UI Implementation Plan

> **Status (2026-12-27):** implemented, synced to `android`, and verified on
> `25091RP04C`; see the design spec §13 for evidence and artifact hashes.
>
> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development
> (recommended) or superpowers:executing-plans to implement this plan task-by-task.
> Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On Android touch tablets at 700dp and wider, replace the phone reader chrome
with a desktop-style single toolbar, add a fixed tablet title bar, floating library
category and reader panels, auto-hidden reader chrome with a persisted switch, and
leave phones, the desktop app, Rust and the reading experience unchanged.

**Architecture:** A shared `PlatformHost.tabletLayout(width)` predicate selects the
tablet branch. The shell title bar gets a touch-tablet mode and a trailing action;
the library reuses its `Scaffold.drawer` but renders it as an inset floating panel;
`ReaderPage` grows a tablet branch that owns its title bar + `ReaderToolbar`, an
auto-hide ticker and a floating panel layer. The auto-hide preference is a new
`reader_chrome_autohide` Riverpod provider. All surface colors and radii come from
existing skin tokens.

**Tech Stack:** Flutter 3.44 / Dart 3.12, Riverpod, existing `SettingsRepository`,
existing `AppGlassSurface` / `AppPanel` tokens. Rust and dependencies unchanged.

**Spec:** `docs/superpowers/specs/2026-12-27-tablet-desktop-floating-ui-design.md`.

**Environment prefix (every Flutter command):**

```bash
export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" \
  PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup \
  CARGO_HOME="$PWD/build/cargo-home" \
  PATH="$PWD/build/flutter-sdk/bin:/home/icefish/.cargo/bin:$PATH"
```

## Global Constraints

- Tablet layout is exactly `PlatformHost.current.touch && !isCompactWidth(width)`
  (width ≥700dp); phones (<700dp), desktop and narrow desktop windows are unchanged.
- All four skins use the same layout; glass surfaces use existing skin tokens and the
  existing `glass_effects` switch. Content (PDF pages, thumbnails, text) stays opaque.
- Reader auto-hide is on by default, 3 seconds, key `reader_chrome_autohide`; off means
  docked controls and center tap does not hide.
- Only one reader floating panel (thumbnails/outline/annotations/AI) is open at a time.
- No new edge-swipe panel gestures; no window manager buttons on Android.
- Preserve phone `PhoneReaderTopBar` / `PhoneReaderBottomBar` and desktop behavior.
- Do not change Rust, dependencies, reading progress, annotations, AI data or import.
- Sync shared work to `android` with `scripts/sync-from-main.sh main`; never commit
  `pubspec.lock` mirror-URL churn.
- Tests: analyze 0, full Flutter suite green, target-device checks on `25091RP04C`,
  APK + AppImage rebuilt, Windows source only.

---

## File Structure

| File | Responsibility |
|---|---|
| `lib/platform/platform_host.dart` | Add `tabletLayout(width)`. |
| `lib/features/shell/tablet_title_bar_row.dart` | New 44dp touch title row: leading / centered title / trailing. |
| `lib/features/shell/app_title_bar.dart` | Add trailing action and use the new row in the touch branch. |
| `lib/router/app_router.dart` | Show tablet library title bar; wire the category toggle. |
| `lib/features/library/library_page.dart` | Tablet category drawer, disable edge drag, filter auto-close, full-width content. |
| `lib/features/reader/providers/reader_chrome_autohide.dart` | Persisted `reader_chrome_autohide` provider. |
| `lib/features/settings/widgets/reader_section.dart` | Add the tablet-only auto-hide switch. |
| `lib/features/reader/widgets/reader_toolbar.dart` | Add a transparent `overlay` mode for the tablet top bar. |
| `lib/features/reader/widgets/tablet_reader_chrome.dart` | New title bar + `ReaderToolbar` shell for the tablet reader. |
| `lib/features/reader/widgets/overlay_panel.dart` | Add a floating panel frame mode (rounded, shadow, blur). |
| `lib/features/reader/reader_page.dart` | Tablet branch, auto-hide ticker, floating panel layer, one-panel coordination. |
| `test/platform_host_test.dart` | Predicate tests. |
| `test/tablet_library_test.dart` | Tablet title bar + drawer tests. |
| `test/reader_chrome_autohide_test.dart` | Setting persistence + visibility tests. |
| `test/tablet_reader_chrome_widget_test.dart` | Chrome widget tests. |
| `test/tablet_reader_test.dart` | Integrated tablet reader tests. |
| `docs/superpowers/specs/2026-12-27-tablet-desktop-floating-ui-design.md` | Add implementation result after verification. |
| `README.md`, `docs/PRODUCT.md`, previous specs | Documentation notes. |

---

### Task 1: Shared tablet predicate and title-bar row

**Files:**
- Modify: `lib/platform/platform_host.dart`
- Create: `lib/features/shell/tablet_title_bar_row.dart`
- Modify: `lib/features/shell/app_title_bar.dart`
- Test: `test/platform_host_test.dart`, `test/tablet_title_bar_test.dart`

**Interfaces:**
- Produces in `PlatformHost`: `bool tabletLayout(double width)`.
- Produces in `tablet_title_bar_row.dart`:
  ```dart
  class TabletTitleBarRow extends StatelessWidget {
    const TabletTitleBarRow({
      super.key,
      required this.title,
      this.leading,
      this.trailing,
    });
    final String title;
    final Widget? leading;
    final Widget? trailing;
  }
  ```
- Adds `Widget? trailing` to `AppTitleBar`.

- [ ] **Step 1: Add failing predicate tests**

In `test/platform_host_test.dart` add a test using existing `_TouchHost` / `_MouseHost`:

```dart
test('tablet layout is touch plus a window at least 700dp wide', () {
  PlatformHost.install(const _TouchHost());
  expect(PlatformHost.current.tabletLayout(699), isFalse);
  expect(PlatformHost.current.tabletLayout(700), isTrue);
  expect(PlatformHost.current.tabletLayout(776), isTrue);
  PlatformHost.install(const _MouseHost());
  expect(PlatformHost.current.tabletLayout(900), isFalse);
});
```

- [ ] **Step 2: Run it and confirm it fails**

Run: `flutter test --no-pub test/platform_host_test.dart`
Expected: FAIL because `tabletLayout` is undefined.

- [ ] **Step 3: Add the predicate**

In `PlatformHost` next to `phoneLayout`:

```dart
bool tabletLayout(double width) => touch && !isCompactWidth(width);
```

- [ ] **Step 4: Create `TabletTitleBarRow`**

The row must have 44dp height, 48dp side slots, a centered single-line title with
ellipsis and the existing `titleSmall` style. A missing side still gets a 48dp
spacer so the title remains centered:

```dart
class TabletTitleBarRow extends StatelessWidget {
  const TabletTitleBarRow({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Align(alignment: Alignment.center, child: leading),
          ),
          Expanded(
            child: Center(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: Align(alignment: Alignment.center, child: trailing),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 5: Wire the row into `AppTitleBar`**

Add `this.trailing` / `final Widget? trailing;`. In the touch branch:

```dart
if (PlatformHost.current.touch) {
  if (!showBack && onMenu == null && trailing == null) {
    return const SizedBox.shrink();
  }
  return SafeArea(
    bottom: false,
    child: Container(
      height: 44,
      decoration: BoxDecoration(
        color: glass?.shellFill ?? surface,
        border: Border(bottom: BorderSide(color: glass?.shellBorder ?? ruleColor)),
      ),
      child: TabletTitleBarRow(
        title: title,
        leading: showBack
            ? IconButton(
                icon: const Icon(LucideIcons.arrowLeft, size: 20),
                tooltip: '返回书库',
                onPressed: () => navigateBack(appRouter),
              )
            : onMenu != null
                ? IconButton(
                    icon: const Icon(LucideIcons.menu, size: 20),
                    tooltip: menuTooltip,
                    onPressed: onMenu,
                  )
                : null,
        trailing: trailing,
      ),
    ),
  );
}
```

The desktop branch keeps its 40dp window controls and ignores `trailing`.

- [ ] **Step 6: Add a touch title-bar test**

`test/tablet_title_bar_test.dart` should install a `_TouchHost`, pump
`Scaffold(body: AppTitleBar(title: '智阅', trailing: IconButton(...)))`, assert the
title, the 44dp height double and the trailing tap callback. Tear down with a
`_MouseHost`.

- [ ] **Step 7: Run tests and analyze**

Run: `flutter test --no-pub test/platform_host_test.dart test/title_bar_test.dart test/tablet_title_bar_test.dart`
Run: `flutter analyze --no-pub`
Expected: all pass / 0 issues.

- [ ] **Step 8: Commit**

```bash
git add lib/platform/platform_host.dart lib/features/shell/tablet_title_bar_row.dart \
  lib/features/shell/app_title_bar.dart test/platform_host_test.dart \
  test/tablet_title_bar_test.dart
git commit -m "feat(ui): add shared tablet title bar row"
```

---

### Task 2: Tablet library drawer and title-bar entry

**Files:**
- Modify: `lib/router/app_router.dart`
- Modify: `lib/features/library/library_page.dart`
- Test: `test/tablet_library_test.dart`

**Interfaces:**
- Consumes `PlatformHost.tabletLayout`, `AppTitleBar.trailing`, existing
  `libraryScaffoldKeyProvider`, `libraryFilterProvider`.
- Produces no new public API; the title bar tooltip is `书库分类`.

- [ ] **Step 1: Write failing tablet library test**

Create a touch-host test that pumps `RbwaApp` at 800×1000 with `seededViewer`,
`FakeSettings`, and an empty `libraryBooksProvider`. Assert:

1. `AppTitleBar` exists and the `书库分类` tooltip exists; `CategoryRail` is absent.
2. `Scaffold.drawerEnableOpenDragGesture` is false on the library scaffold.
3. Tapping `书库分类` opens a `Drawer` containing `CategoryRail`.
4. Tapping `最近使用` changes `libraryFilterProvider` and closes the drawer.
5. The title row starts at x=24 (no 208dp rail), and no exception is reported.

Use an `_EmptyBooks extends LibraryBooksNotifier` like `test/library_shell_test.dart`.

- [ ] **Step 2: Run it to confirm failure**

Run: `flutter test --no-pub test/tablet_library_test.dart`
Expected: FAIL because the tablet library has no title-bar action/drawer.

- [ ] **Step 3: Wire the title-bar trailing action**

In `app_router.dart` compute:

```dart
final tablet = PlatformHost.current.tabletLayout(
  MediaQuery.sizeOf(context).width,
);
final tabletLibrary =
    destination == ShellDestination.library && tablet;
```

Pass to `AppTitleBar`:

```dart
trailing: tabletLibrary
    ? IconButton(
        tooltip: '书库分类',
        icon: const Icon(LucideIcons.panelLeftOpen, size: 20),
        onPressed: () {
          final state = ref.read(libraryScaffoldKeyProvider).currentState;
          if (state == null) return;
          if (state.isDrawerOpen) {
            state.closeDrawer();
          } else {
            state.openDrawer();
          }
        },
      )
    : null,
```

Phone compact keeps its existing left `onMenu`; desktop keeps window controls.

- [ ] **Step 4: Build the tablet drawer**

In `LibraryPage` add `final tablet = PlatformHost.current.tabletLayout(width);`,
`final showContentOnly = compact || tablet;`. Build the drawer:
- phone/narrow desktop: existing 280dp Drawer;
- tablet: `Drawer(width: 232, backgroundColor: Colors.transparent,
  surfaceTintColor: Colors.transparent, elevation: 0,
  child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(12),
  child: AppGlassSurface(layer: AppGlassLayer.shell, blur: true,
  child: const CategoryRail(width: 208)))))`.

Set:

```dart
drawerEnableOpenDragGesture: !tablet,
drawerScrimColor: tablet ? scheme.scrim.withValues(alpha: 0.32) : null,
body: showContentOnly ? content : Row(...existing docked rail...),
```

Add a build-time listener that closes the tablet drawer after a filter change:

```dart
ref.listen(libraryFilterProvider, (_, __) {
  if (!tablet) return;
  final state = scaffoldKey?.currentState;
  if (state != null && state.isDrawerOpen) state.closeDrawer();
});
```

The listener is registered for all builds but only closes on tablets; tab switches
inside the rail do not change the filter provider and therefore keep it open.

- [ ] **Step 5: Run tests and analyze**

Run: `flutter test --no-pub test/tablet_library_test.dart test/library_shell_test.dart test/library_filter_test.dart test/library_ui_test.dart`
Expected: pass. Fix any text/position assertions that legitimately changed only on
the new tablet path.

- [ ] **Step 6: Commit**

```bash
git add lib/router/app_router.dart lib/features/library/library_page.dart test/tablet_library_test.dart
git commit -m "feat(ui): add tablet library title bar and floating category drawer"
```

---

### Task 3: Auto-hide preference and settings switch

**Files:**
- Create: `lib/features/reader/providers/reader_chrome_autohide.dart`
- Modify: `lib/features/settings/widgets/reader_section.dart`
- Test: `test/reader_chrome_autohide_test.dart`

**Interfaces:**
- Produces:
  ```dart
  final readerChromeAutohideProvider =
      NotifierProvider<ReaderChromeAutohide, bool>(ReaderChromeAutohide.new);
  ```
  `ReaderChromeAutohide.set(bool value)` flips immediately and persists.
- Persisted key: `reader_chrome_autohide`.

- [ ] **Step 1: Write failing provider + visibility tests**

Provider test with `FakeSettings({'reader_chrome_autohide': 'false'})` expects the
provider to settle on `false`, then `set(true)` records `'true'`. A second test with
no key expects `true`. Use a small wait (`await Future<void>.delayed(Duration.zero)`)
or `pumpEventQueue` for hydration.

Settings visibility test pumps `SettingsPage` with `PlatformHost.install(_TouchHost())`
at 900×1400 and asserts `自动隐藏阅读工具栏` is present; at 640×1000 with the same
host it is absent. Use `FakeSettings`, `FakeAiRepo`, `FakeTranslationRepo` as in
`test/settings_layout_test.dart`.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/reader_chrome_autohide_test.dart`
Expected: FAIL (missing provider/row).

- [ ] **Step 3: Add the provider**

Copy the `GlassEffectsController` pattern:

```dart
class ReaderChromeAutohide extends Notifier<bool> {
  static const _key = 'reader_chrome_autohide';

  @override
  bool build() {
    _hydrate();
    return true;
  }

  Future<void> _hydrate() async {
    final value = await loadSetting(
      ref.read(settingsRepositoryProvider),
      _key,
      (raw) => raw == 'true' ? true : (raw == 'false' ? false : null),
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
```

- [ ] **Step 4: Add the switch row**

In `ReaderSection` after the outline switch, conditionally show:

```dart
if (PlatformHost.current.touch &&
    !isCompactWidth(MediaQuery.sizeOf(context).width))
  SettingsSwitchRow(
    title: '自动隐藏阅读工具栏',
    description: '停止操作约 3 秒后收起标题栏和工具栏，点页面中部重新显示；关闭后保持常显',
    value: ref.watch(readerChromeAutohideProvider),
    onChanged: (v) => ref.read(readerChromeAutohideProvider.notifier).set(v),
  ),
```

- [ ] **Step 5: Run tests and analyze**

Run: `flutter test --no-pub test/reader_chrome_autohide_test.dart test/settings_layout_test.dart`
Run: `flutter analyze --no-pub`
Expected: pass / 0 issues.

- [ ] **Step 6: Commit**

```bash
git add lib/features/reader/providers/reader_chrome_autohide.dart \
  lib/features/settings/widgets/reader_section.dart test/reader_chrome_autohide_test.dart
git commit -m "feat(reader): add persisted tablet auto-hide switch"
```

---

### Task 4: Tablet reader chrome widgets

**Files:**
- Modify: `lib/features/reader/widgets/reader_toolbar.dart`
- Create: `lib/features/reader/widgets/tablet_reader_chrome.dart`
- Test: `test/tablet_reader_chrome_widget_test.dart`

**Interfaces:**
- `ReaderToolbar` adds `bool overlay = false`; overlay mode omits its own filling,
  border and shadow while keeping height 48 and all controls.
- `TabletReaderChrome`:
  ```dart
  class TabletReaderChrome extends ConsumerWidget {
    const TabletReaderChrome({
      super.key,
      required this.onBack,
      this.onHide,
      this.showHide = false,
    });
    final VoidCallback onBack;
    final VoidCallback? onHide;
    final bool showHide;
  }
  ```

- [ ] **Step 1: Write a failing chrome-widget test**

Pump a `ProviderScope` with `seededViewer(ViewerState(book: testBook(title: '样书'), ...))`
and a `MaterialApp` containing `TabletReaderChrome(onBack: ..., onHide: ...,
showHide: true)` at 800×800. Assert: text `样书`, `返回书库` tooltip, `收起界面`
tooltip, `reader-toolbar` key, and that tapping the hide button calls the callback.

- [ ] **Step 2: Run it to confirm failure**

Run: `flutter test --no-pub test/tablet_reader_chrome_widget_test.dart`
Expected: FAIL (widget/file missing).

- [ ] **Step 3: Add overlay mode to `ReaderToolbar`**

Add `this.overlay = false`. Only build the existing color/border when `!overlay`;
keep padding, height and children unchanged:

```dart
decoration: overlay
    ? null
    : BoxDecoration(
        color: glass?.shellFill ?? theme.colorScheme.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: glass?.shellBorder ?? ruleColor)),
      ),
```

- [ ] **Step 4: Build `TabletReaderChrome`**

Use `AppGlassSurface(layer: AppGlassLayer.shell, radius: 0, blur: true,
border: false, shadow: false)` around a column containing:
1. `Padding(top: MediaQuery.paddingOf(context).top)` with a `TabletTitleBarRow`:
   leading back button (`返回书库`), trailing hide button (`chevronDown`, tooltip
   `收起界面`) when `showHide`, title from
   `ref.watch(viewerProvider.select((s) => s.book?.title)) ?? '阅读器'`.
2. A foreground bottom hairline under the title row.
3. `const ReaderToolbar(overlay: true)`.

Then a foreground bottom hairline around the whole chrome. Total content height must
stay `safeTop + 44 + 48` (use foreground borders, not layout dividers).

- [ ] **Step 5: Run tests and analyze**

Run: `flutter test --no-pub test/tablet_reader_chrome_widget_test.dart test/reader_chrome_skin_test.dart test/reader_toolbar_test.dart`
Expected: pass.

- [ ] **Step 6: Commit**

```bash
git add lib/features/reader/widgets/reader_toolbar.dart \
  lib/features/reader/widgets/tablet_reader_chrome.dart \
  test/tablet_reader_chrome_widget_test.dart
git commit -m "feat(reader): add tablet title bar and overlay toolbar shell"
```

---

### Task 5: Integrate tablet reader chrome, auto-hide and floating panels

**Files:**
- Modify: `lib/features/reader/widgets/overlay_panel.dart`
- Modify: `lib/features/reader/reader_page.dart`
- Test: `test/tablet_reader_test.dart`

**Interfaces:**
- `OverlayPanel` adds `bool floating = false`; floating mode uses
  `AppGlassSurface(layer: shell, blur: true, border: true, shadow: true, radius:
  spec?.panelRadius)` for glass and non-glass skins. Non-floating behavior is
  unchanged.
- `ReaderPage` tablet branch uses `TabletReaderChrome`, keeps `_tabletChromeVisible`,
  runs a 250ms periodic idle ticker, cancels it when not on a tablet or disposed.
- One-at-a-time panel coordination is implemented in `ReaderPage` through
  `ref.listenManual` on `aiProvider.aiPanelOpen` and `viewerProvider.openSidebar`.
  The AI panel already has its close `IconButton` (`关闭 AI 面板`).

- [ ] **Step 1: Write failing integrated reader tests**

Create `test/tablet_reader_test.dart` using the `_SeededViewer` pattern from
`test/reader_dock_integration_test.dart` plus `_TouchHost` and size 900×900. Install
`FakeSettings`. Assert:

1. Tablet uses `TabletReaderChrome` and one `ReaderToolbar`; `ReaderDockPanel` is
   absent; opening thumbnails shows `OverlayPanel` (floating) with a `ThumbnailRail`
   starting 12dp from the left, and closing it restores.
2. With default settings, the top chrome is present after pump; after pumping ~3.5s
   and settling its animation, the hide wrapper has `IgnorePointer.ignoring == true`.
3. Reporting a center tap via
   `ProviderScope.containerOf(...).read(readerTapProvider.notifier).report(0.5)`
   toggles it back visible.
4. With `FakeSettings({'reader_chrome_autohide': 'false'})` the top chrome stays
   visible after 4s, and a center tap leaves it visible.
5. Opening thumbnails pauses auto-hide: after 4s the top chrome is still visible;
   opening AI while thumbnails are open closes the thumbnails; closing AI returns
   to the reader with the chrome visible.
6. After pumping the reader, no periodic timer remains pending after dispose.

Use the `tester.runAsync` / fake-page settling pattern from
`test/reader_dock_integration_test.dart`. Add a stable test key such as
`tablet-reader-chrome-overlay` for the visibility wrapper.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/tablet_reader_test.dart`
Expected: FAIL; tablet currently shows phone/docked behavior.

- [ ] **Step 3: Extend `OverlayPanel` with floating mode**

Add the `floating` flag and build a rounded `AppGlassSurface` shell for floating.
The existing compact/phone branch remains untouched (radius 0, blur true, no border,
no shadow).

- [ ] **Step 4: Add the tablet ReaderPage branch**

In `ReaderPage`:

- Add `_tabletChromeVisible = ValueNotifier<bool>(true)`, `_autoHideTicker`,
  `_autoHideIdle`, `_activePointers`, `_scrollActive`, `_lastTabletLayout`,
  `_appPaused`, and a `WidgetsBindingObserver` mixin.
- Add `_scheduleAutoHideSync()` called from `build`; it starts/stops the periodic
  ticker and normalizes state:
  - tablet + auto-hide on → ticker;
  - tablet + auto-hide off → visible;
  - leaving tablet → phone chrome visible and ticker stopped;
  - when entering tablet with both sidebar and AI open, close the sidebar (AI wins).
- Ticker: only when the reader content is ready and tablet + auto-hide. First enforce
  visibility when a side panel or mark tool is active (paused/forced rules); when
  visible and not paused, accumulate the 3s idle; hide at the threshold.
- Pause conditions: pointer down, scrolling, app not resumed, side panel/AI open,
  mark mode, modal route not current, dialog/menu/sheet, selection/composer/note.
  Opening panels and mark mode force visibility.
- Center tap in `_handleReaderTap`: for tablet, no-op when auto-hide off or forced;
  otherwise toggle `_tabletChromeVisible`; never affect phone `_chromeVisible`.
- Track pointer down/up with a `Listener` around the tablet layout and reset idle;
  track `ScrollStart/EndNotification` in `_buildContent`.
- Add `_buildTabletLayout`:
  - auto-hide on: `Stack` of full-bleed content, panel layer at top inset
    `safeTop + 44 + 48` when a panel is open, and the `TabletReaderChrome` overlay
    animated by `AnimatedSlide` + `AnimatedOpacity` (180ms; respect
    `MediaQuery.disableAnimations`). Hide wrapper uses `IgnorePointer` +
    `ExcludeSemantics`.
  - auto-hide off: `Column` with the same chrome and `Expanded(Stack(content,
    panel layer))`.
  - wrap the whole thing in the pointer listener.
- Panel layer:
  - left: `Positioned(left: 12, top: 12, bottom: 12 + padding.bottom)` containing
    `OverlayPanel(floating: true, title: ..., onClose: ...)` + `PanelResizeHandle`;
  - right AI: mirror it with handle on the left, `AiPanelSide`, and
    `AppGlassSurface` floating frame;
  - scrim via `ModalBarrier` 32% theme scrim;
  - widths from `panelLayoutProvider`; resize callbacks call
    `resizeSidebar` / `resizeAiPanel` and `commit` exactly as the desktop branch;
  - show AI instead of the left sidebar if both are somehow true.
- Add one-panel listeners in `initState` (and close any persisted AI panel after the
  first post-frame for a tablet) and dispose all subscriptions/timers/notifiers.
- Keep the existing phone and desktop branches untouched.
- Skip `bars` when tablet; the shell already skips its title bar for touch reader.

- [ ] **Step 5: Run new reader tests and regressions**

Run:
`flutter test --no-pub test/tablet_reader_test.dart test/reader_dock_integration_test.dart test/reader_open_gate_test.dart test/reader_chrome_skin_test.dart test/reader_touch_layout_test.dart`
Expected: pass. Fix any tests that used a touch host at ≥700dp while assuming phone
chrome; phone/desktop tests must continue to pass unchanged.

- [ ] **Step 6: Analyze and commit**

Run: `flutter analyze --no-pub`
Expected: 0 issues.

```bash
git add lib/features/reader/widgets/overlay_panel.dart \
  lib/features/reader/reader_page.dart test/tablet_reader_test.dart
git commit -m "feat(reader): use tablet title bar, auto-hide and floating panels"
```

---

### Task 6: Verification, Android sync, docs, builds and device check

**Files to update:**
- `docs/superpowers/specs/2026-12-27-tablet-desktop-floating-ui-design.md` —
  implementation results and any verified deviation (for example the AI panel
  already had its close button).
- `README.md`, `docs/PRODUCT.md` — tablet UI description.
- `docs/superpowers/specs/2026-12-27-glass-skin-design.md` §11 and
  `docs/design/skins/README.md` — note the extended glass blur scope.
- `docs/superpowers/specs/2026-12-27-android-physical-dpi-and-touch-design.md` —
  note that tablet sidebars are now overlays and no longer reduce the reading width.

- [ ] **Step 1: Run the full main suite**

Run `flutter analyze --no-pub` then `flutter test --no-pub` under the environment
prefix. Restore any `pubspec.lock` mirror churn with `git restore pubspec.lock`.
Commit only intentional changes.

- [ ] **Step 2: Sync and verify the Android worktree**

```bash
cd /Data/Zhiyue/build/android-wt
git restore pubspec.lock 2>/dev/null || true
bash scripts/sync-from-main.sh main
cd /Data/Zhiyue/build/android-wt
# Java 21 environment, then:
flutter analyze --no-pub
flutter test --no-pub
```

Update Android-only tests if they assumed phone chrome at ≥700dp; keep phone chrome
tests. Restore `pubspec.lock` again if generated.

- [ ] **Step 3: Build artifacts**

- Android: `bash scripts/build_android.sh --release` with JDK 21 (see prior build
  docs); verify signature v2, arm64, 16KB alignment, and copy to both `dist/` dirs.
- Linux: `RBWA_OCR_MODELS_SRC=/Data/Zhiyue/android/app/src/main/assets/models
  ZHIYUE_SKIP_LAUNCHER=1 bash scripts/build_retain_bundle.sh 1.1.0`; verify the
  unpacked AppImage still contains the engine, OCR models and bundled fonts.
- Windows: source only.

- [ ] **Step 4: Real-device checks on `25091RP04C`**

Install the new APK, preserve user data, and run the spec §10.4 checklist:
library title bar/drawer, reader single toolbar, 3s auto-hide, center tap, scroll and
page-flip reset, panels pause/one-at-a-time, auto-hide off docked, settings
persistence after force-stop/restart, orientation and split-width, glass on/off and a
non-glass skin. Restore any device settings changed for testing.

- [ ] **Step 5: Final commits and clean-state check**

Commit docs and any fixes; ensure both worktrees are clean (except ignored build
artifacts), record implementation evidence in the spec, and report artifact paths and
hashes.

## Self-Review Notes

- Spec coverage: Tasks 1–2 cover §3 and §5; Task 3 covers §8; Tasks 4–5 cover §4,
  §6, §7 and §9; Task 6 covers §10 and §12. The auto-hide off docked mode, tab-only
  library closing, no-edge-swipe rule and one-panel rule are explicitly tested.
- Type consistency: `tabletLayout`, `TabletTitleBarRow.trailing`,
  `TabletReaderChrome`, `ReaderToolbar.overlay`, `OverlayPanel.floating` and
  `readerChromeAutohideProvider` are the only new shared names.
- No placeholders: each task names exact files, interfaces, behavior and commands;
  implementation steps above are directly executable.
