# Android Physical DPI / Touch Implementation Plan

> **Status (2026-12-27):** implemented, synced to `android`, and verified on
> `25091RP04C`; see the design spec §9 for evidence and remaining manual checks.

> **For agentic workers:** execute task-by-task in the current checkout. Shared
> work is committed on `main`; Android-only files are committed on `android`
> after `scripts/sync-from-main.sh main`. Keep the working tree clean between
> tasks.

**Goal:** Add Android native physical-DPI auto reading, a touch-only
fit-to-width default for unprogressed books (5 logical px side margins), and
single-page horizontal touch pan, then sync to the Android branch, audit touch
behavior on the user's tablet, and rebuild the Linux/Android deliverables.

**Architecture:** Shared UI gets touch-capable default-fit and pan behavior
gated by `PlatformHost.touch`. Android reads its active display via a new
`rbwa/system` method and maps the result through the existing
`MonitorMetrics.fromPlatformMap` / calibration controller.

**Environment prefix (every Flutter/Rust command):**

```bash
export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" \
  PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup \
  CARGO_HOME="$PWD/build/cargo-home" \
  PATH="$PWD/build/flutter-sdk/bin:/home/icefish/.cargo/bin:$PATH"
```

## Task 1 — Touch default fit width

**Files:** `lib/features/reader/providers/viewer_provider.dart`,
`lib/features/reader/providers/zoom_levels.dart`,
`lib/features/reader/widgets/pdf_page_scroll.dart`, corresponding tests.

**Behavior:** `fitWidthZoom(viewportWidth, pageWidthPt, k)` with a 5 logical px
margin each side; `ViewerState.fitToWidth` set only for a touch open with no
saved progress and single mode; state clears on any manual zoom or non-single
mode; it refits while active when viewport/page width/K changes and never
schedules a progress save itself.

**Steps:**

1. Add unit tests for `fitWidthZoom` (normal fit, >100% fit, min/max clamp,
   5px margins, invalid inputs).
2. Add viewer-provider tests for the flag (new book vs saved progress, manual
   zoom clears, fit update keeps flag, mode switch clears).
3. Add a widget test with a touch platform host: viewport 500×600, K=2, page
   width 400pt → page renders at width 490 with 5px side gaps; rotation/width
   change refits; desktop host remains at seeded zoom.
4. Implement and run focused tests, `flutter analyze`, then commit.

## Task 2 — Single-page horizontal pan (touch)

**Files:** `lib/features/reader/widgets/pdf_page_scroll.dart`, tests.

**Behavior:** On touch, `_SingleScroll` wraps each page with the existing
center-anchored horizontal scroll behavior (`_RowScroll`) instead of
`ClipRect` + `UnconstrainedBox`. Desktop path unchanged. Vertical scroll,
selection, and page chrome stay intact.

**Steps:**

1. Add a widget test with a touch host and a page wider than the viewport:
   horizontal scroll view exists and can move; desktop host does not get it.
2. Implement minimally; run focused tests and analyze; commit.

## Task 3 — Calibration page narrow-screen guard

**Files:** `lib/features/settings/widgets/display_calibration_page.dart`, tests.

**Behavior:** A 210 mm reference line that cannot be fully displayed is
replaced by a rotate/widen message; save is disabled until the line fits;
adjust controls remain so an oversized stored multiplier can be reduced.
Exactly 5px margins are not required for calibration, but clipping is never
silently treated as a valid reference line.

**Steps:**

1. Add widget tests with a narrow viewport (line doesn't fit → message/save
   disabled; wider viewport → line returns and save works; high stored
   multiplier can be reduced back into view).
2. Implement with `LayoutBuilder`; update the existing high-multiplier test
   (the line is intentionally absent while out of the screen) and run focused
   tests/analyze.
3. Commit after the full shared gate.

## Task 4 — Sync main into android

**Steps:**

1. Resolve the pre-existing Android worktree `rust/Cargo.lock` change
   (main's lock is already 1.1.0). Ensure no tracked dirt remains.
2. In `/Data/Zhiyue/build/android-wt` run `bash scripts/sync-from-main.sh main`
   and resolve any merge conflicts while preserving Android-owned paths.
3. Add any newly created Android-only test files to
   `.platform/android-owned.txt`.
4. Run the Android branch full Flutter and Rust gates; commit the sync.

## Task 5 — Android native display metrics

**Files (android branch):** `android/app/src/main/kotlin/.../SystemBridge.kt`,
`lib/core/platform/platform.dart`, `lib/platform/android/android_host.dart`,
new Android tests.

**Steps:**

1. Add `displayMetrics` to `SystemBridge`: active Activity display, real
   metrics, panel-physical mm paired with current orientation, manufacturer/
   model; guard invalid/absent values.
2. Add `PlatformBridge.displayMetrics()`, `AndroidPlatformHost.currentMonitorMetrics`
   (catch channel errors → null → 96 fallback).
3. Implement a metrics/resume display-change observer that filters no-op
   keyboard metrics changes and calls the shared refresh callback.
4. Add tests for metric-map parsing and the change callback; compile Kotlin.
   Build debug APK and install on `192.168.1.7:43117` (currently no app/data).
5. On the tablet, verify auto PPI/label in both orientations, manual A4
   calibration (landscape), save + relaunch, and fallback behavior.

## Task 6 — Touch audit and fixes

Run the full audit checklist in spec §7 on `25091RP04C`:

- fit margins in portrait/landscape, page turns, rotation, panels, 100% reset,
  horizontal pan and gesture conflicts;
- display metrics/calibration and settings flows;
- synced UI hit areas, bottom sheets, keyboard, selection handles, edge page
  turns, back gesture, immersive/keep-awake, visual regressions;
- render sharpness/cache budget and page-flip smoothness.

Fix concrete failures with regression tests; commit on the appropriate branch
(shared fixes to main then sync). Do not refactor unrelated shipped behavior.

Record device observations in the progress ledger before each fix round.

## Task 7 — Deliverables and final gates

1. Full shared gates on `main`: analyze 0, full Flutter tests, Rust tests,
   release Rust build; confirm the working tree is clean.
2. Rebuild `dist/ZhiYue-1.1.0-retainpdf-x86_64.AppImage`; verify the channel
   string and artifact.
3. Build Android release APK (`scripts/build_android.sh --release`), verify
   16 KB alignment and output; final install/verification on the tablet.
4. Confirm Windows source on main builds from documented Windows steps (no exe
   produced here); record the exact build pointers.
5. Final whole-change review, update status docs, present artifacts and
   remaining manual checks.
