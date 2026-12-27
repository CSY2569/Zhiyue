# 透蓝（glass）皮肤 Implementation Plan

> **Status (2026-12-27):** implemented, synced to `android`, and verified on
> `25091RP04C`; see the design spec §11 for evidence and delivery hashes.

> **For agentic workers:** execute task-by-task in the current checkout. Shared
> work is committed on `main`; Android-only files are committed on `android`
> after `scripts/sync-from-main.sh main`. Keep the working tree clean between
> tasks. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Add the fourth switchable skin 「透蓝」 (AppSkin.glass): Notein-style
translucent glass chrome over opaque reading content, a bundled WenKai title
font, a persistent glass-effects switch, and full light/dark coverage.

**Architecture:** Skin tokens live in `SkinColors`/`SkinSpec` and are consumed
through `ThemeData`. `GlassSpec` carries all glass material tokens; only
`AppSkin.glass` has one. `AppGlassSurface` and `AppBackdrop` are the only two
shared glass primitives. Components read tokens, never `AppSkin.glass`
directly. Reading palettes stay independent and unchanged.

**Tech Stack:** Flutter 3.44 / Dart 3.12, Riverpod, Rust unchanged,
fontTools for the build-time font subset.

**Spec:** `docs/superpowers/specs/2026-12-27-glass-skin-design.md`.

**Environment prefix (every Flutter command):**

```bash
export HOME="$PWD/build/home" XDG_CONFIG_HOME="$PWD/build/home/.config" \
  PUB_CACHE="$PWD/build/pubcache" RUSTUP_HOME=/home/icefish/.rustup \
  CARGO_HOME="$PWD/build/cargo-home" \
  PATH="$PWD/build/flutter-sdk/bin:/home/icefish/.cargo/bin:$PATH"
```

For fontTools, this machine's tool is available with:

```bash
export PYTHONPATH=/home/icefish/.cache/uv/archive-v0/CL0xj9iJUv-Tzt-P
```

## Global Constraints

- Default skin stays `AppSkin.editorial`; existing `app_skin` values unchanged.
- No new reading theme; `ReadingTheme` and `ReadingPalette` stay untouched.
- Glass only makes chrome translucent; PDF pages, covers and long text stay
  opaque. Card layer never uses live blur; shell blur only where it covers
  dynamic content.
- All skin choices are token-driven; no `skin == AppSkin.glass` in widgets
  (only in tests/theme token selection).
- Existing three skins must render identically except the fourth segment.
- Font target increment ≤ 5MB; OFL license registered in `docs/THIRD_PARTY.md`.
- Rust code is not modified.
- `pubspec.lock` mirror-URL churn must not be committed.

---

### Task 1: Brand the WenKai title font

**Files:**
- Create: `third_party/fonts/lxgw-wenkai/LXGWWenKaiScreen-Regular.ttf` (upstream
  TTF v1.235, 16MB) and `OFL.txt` from the `lxgw-wenkai-subset` npm package.
- Create: `third_party/fonts/lxgw-wenkai/SOURCE.md` with package/version and
  SHA-256 of the TTF.
- Modify: `scripts/subset_ui_font.sh` to also generate the Kai subset.
- Create: `assets/fonts/ZhiYueKai-Regular.ttf` and `assets/fonts/ZhiYueKai-OFL.txt`.
- Modify: `pubspec.yaml` fonts section.
- Modify: `docs/THIRD_PARTY.md`.
- Test: `test/ui_font_assets_test.dart`.

- [ ] **Step 1: Put the upstream font in the repository**

Extract from `build/fontprobe/package/ttf/lxgwwenkaiscreen.original.v1.235.ttf`
and `build/fontprobe/package/OFL.txt` (downloaded from
`lxgw-wenkai-subset@1.235.2`). Compute `sha256sum`, write `SOURCE.md`, and copy
`OFL.txt` to `assets/fonts/ZhiYueKai-OFL.txt`.

- [ ] **Step 2: Extend the subset script**

Add a second source/output pair in `scripts/subset_ui_font.sh`:

```bash
KAI_SRC="$ROOT/third_party/fonts/lxgw-wenkai/LXGWWenKaiScreen-Regular.ttf"
KAI_OUT="$ROOT/assets/fonts/ZhiYueKai-Regular.ttf"
```

Generate with the same `"${RUN[@]}" "$SRC" ...` invocation for both fonts.
Expected Kai output: ~3.5MB, 7655 glyphs, family name `LXGW WenKai Screen`;
`ZhiYueKai` is the Flutter family alias.

- [ ] **Step 3: Register the Flutter font family**

```yaml
    - family: ZhiYueKai
      fonts:
        - asset: assets/fonts/ZhiYueKai-Regular.ttf
          weight: 400
```

- [ ] **Step 4: Add the asset test**

`test/ui_font_assets_test.dart` asserts both font files exist, Kai is ≤ 5MB,
and `pubspec.yaml` contains `family: ZhiYueKai` and `weight: 400`.

- [ ] **Step 5: Update THIRD_PARTY and commit**

Register upstream URL/version/license. Commit:
`feat(fonts): add WenKai Screen title subset for the glass skin`.

---

### Task 2: Skin tokens, glass model, and theme

**Files:**
- Modify: `lib/core/theme/app_skin.dart` (enum, `TitleSpec`, `GlassSpec`,
  `SkinColors`, `SkinSpec`).
- Modify: `lib/core/theme/app_theme.dart`.
- Create: `lib/core/theme/glass_effects_controller.dart`.
- Test: `test/app_skin_test.dart`, `test/glass_skin_test.dart`.

**Interfaces (produced):**

```dart
enum AppSkin { editorial, graphite, warm, glass }

@immutable
class TitleSpec {
  const TitleSpec({
    required this.family,
    required this.applyToTextTheme,
    required this.themeWeight,
    required this.themeLetterSpacing,
    required this.overlayWeight,
    required this.overlayLetterSpacing,
    required this.cardWeight,
  });
  final String? family;
  final bool applyToTextTheme;
  final FontWeight themeWeight;
  final double themeLetterSpacing;
  final FontWeight overlayWeight;
  final double? overlayLetterSpacing;
  final FontWeight cardWeight;
}

@immutable
class GlassSpec {
  const GlassSpec({
    required this.shellFill,
    required this.shellFallbackFill,
    required this.shellBorder,
    required this.shellHighlight,
    required this.cardFill,
    required this.cardFallbackFill,
    required this.cardBorder,
    required this.cardHighlight,
    required this.shellBlurSigma,
    required this.cardBlurSigma,
    required this.auraBase,
    required this.auraGlowA,
    required this.auraGlowB,
  });
  GlassSpec noEffects();
  // fields above
}

final glassEffectsProvider =
    NotifierProvider<GlassEffectsController, bool>(GlassEffectsController.new);
```

`TitleSpec` values:
- editorial: `family:'ZhiYueSerif', applyToTextTheme:true, themeWeight:w700,
  themeLetterSpacing:0.6, overlayWeight:w700, overlayLetterSpacing:null,
  cardWeight:w600`
- graphite/warm: `family:null, applyToTextTheme:false, themeWeight:w600,
  themeLetterSpacing:0, overlayWeight:w600, overlayLetterSpacing:0.3,
  cardWeight:w600`
- glass: `family:'ZhiYueKai', applyToTextTheme:true, themeWeight:w400,
  themeLetterSpacing:0, overlayWeight:w400, overlayLetterSpacing:0,
  cardWeight:w400`

`SkinColors.glass` initial values (from the spec §2.1/§2.3/§2.4):
- light: background `#EDF2FB`, surface `#F4F7FE`, card `#F8FAFF`, text
  `#182033`, muted `#58657C`, accent `#3357E8`, onAccent `#FFFFFF`,
  accentContainer `#DEE8FF`, onAccentContainer `#1E3275`, secondary `#5D6B8A`,
  onSecondary `#FFFFFF`, error `#B33C3C`, hairline `0x1F1A223A`,
  radius 10/14/24/18; shadows `0x1F243A6E`/`0x14243A6E`/`0x24243A6E` with
  36/18/14 blur and offsets (0,14)/(0,8)/(0,6).
- dark: background `#11141C`, surface `#171B26`, card `#1D2230`, text
  `#F0F4FF`, muted `#96A2BA`, accent `#8FAEFF`, onAccent `#0B1220`,
  accentContainer `#27395F`, onAccentContainer `#E2ECFF`, secondary `#A7B3CB`,
  onSecondary `#0E1219`, error `#FF8A8A`, hairline `0x24F0F4FF`, same radii;
  shadows `0x3D000000`/`0x33000000`/`0x66000000` with 40/18/14 blur and
  offsets (0,16)/(0,8)/(0,6). GlassSpec values as in spec §2.4.

- [ ] **Step 1: Write failing token tests** in `test/app_skin_test.dart`:
  parse `glass`, default remains editorial, radius/shadow/color/token values,
  `SkinSpec.of(AppSkin.glass, Brightness.light, glassEffects:false)` has
  `blurSigma == 0` and fallback fills, `GlassSpec.noEffects()`.
- [ ] **Step 2: Implement tokens** (`AppSkin.glass`, classes, required fields).
- [ ] **Step 3: Implement `GlassEffectsController`**

```dart
class GlassEffectsController extends Notifier<bool> {
  static const _key = 'glass_effects';
  @override bool build() { _hydrate(); return true; }
  Future<void> _hydrate() async {
    final value = await loadSetting(ref.read(settingsRepositoryProvider),
        _key, _parse);
    if (value != null) state = value;
  }
  bool? _parse(String raw) => raw == 'true' ? true : raw == 'false' ? false : null;
  Future<void> set(bool enabled) async {
    state = enabled;
    await persistSetting(ref.read(settingsRepositoryProvider), _key,
        enabled ? 'true' : 'false');
  }
}
```

- [ ] **Step 4: Update `AppTheme`**
  - `forSkin(..., bool glassEffects = true)`; `SkinSpec.of(..., glassEffects:)`.
  - `focusHalo`: glass uses `accent.withValues(alpha: 0.28)`.
  - title styles use `t.title` exactly as existing behavior for A/B/C.
  - `scaffoldBackgroundColor: skin == AppSkin.glass ? Colors.transparent : null`.
  - Popup/bottom-sheet/dialog theme background uses `t.glass?.shellFallbackFill`
    when present; input fill uses `t.glass?.shellFallbackFill ?? t.card`.
- [ ] **Step 5: Run tests** and commit.

---

### Task 3: Migrate title-font call sites

**Files:** `lib/core/widgets/app_overlay.dart`,
`lib/features/ai/widgets/result_card.dart`,
`lib/features/settings/widgets/settings_widgets.dart`,
`lib/features/library/widgets/book_tile.dart`, tests
(`settings_skin_test.dart`, `ai_surfaces_skin_test.dart`,
`empty_loading_skin_test.dart`).

- [ ] Use `spec?.title.overlayWeight`, `spec?.title.overlayLetterSpacing`,
  `spec?.title.family` and `spec?.title.cardWeight`; remove all `serifTitles`
  references and direct `'ZhiYueSerif'` literals in lib.
- [ ] Book card titles use `spec?.title.family` only when glass (`glass != null`)
  to keep A/B/C titles sans as shipped.
- [ ] Update tests to read the new token fields. Commit.

---

### Task 4: Shared glass primitives and app backdrop

**Files:**
- Create: `lib/core/widgets/app_glass_surface.dart`
- Modify: `lib/app.dart`
- Test: `test/glass_surface_test.dart`.

**Interfaces (produced):**

```dart
enum AppGlassLayer { shell, card }

class AppGlassSurface extends StatelessWidget {
  const AppGlassSurface({
    super.key,
    required this.child,
    this.layer = AppGlassLayer.shell,
    this.radius,
    this.blur = true,
    this.border = true,
    this.highlight = true,
    this.shadow = true,
    this.planeColor,
    this.planeBorderColor,
    this.planeShadow,
    this.padding,
    this.clipBehavior = Clip.antiAlias,
  });
  // glass path: fill/border/highlight by layer, shell blur when blur==true,
  // shadow from spec.panelShadow/cardShadow; cardBlurSigma is 0.
  // non-glass path: flat DecoratedBox using planeColor/planeBorderColor/
  // planeShadow (falling back to surfaceContainerLow / cardColor / hairline /
  // panelShadow / cardShadow), preserving the three existing skins.
}

class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});
  // returns child unchanged unless spec.glass != null; otherwise paints
  // auraBase + two radial auraGlows behind child (no animation, no blur).
}
```

- [ ] `AppBackdrop` added in `MaterialApp.builder` only when the active skin is
  glass; `glassEffects` watched and passed to `AppTheme.forSkin`.
- [ ] Test: glass theme returns glass tokens; `AppBackdrop` finds gradients;
  non-glass returns child only; `glassEffects:false` removes blur.
- [ ] Commit `feat(theme): add glass skin tokens and shared glass surfaces`.

---

### Task 5: Appearance settings

**Files:** `lib/features/settings/widgets/appearance_section.dart`,
`test/appearance_section_test.dart`, `test/settings_skin_test.dart`.

- [ ] Add 4th segment `AppSkin.glass` labelled 「透蓝」; swatch uses its accent.
- [ ] When available width < 480, render the four skin choices as a 2×2
  `Wrap` of compact `SegmentedButton`-style chips (same selection semantics),
  otherwise the existing single `SegmentedButton` with four segments. Maintain
  testability with `Key('skin-swatch-${skin.name}')` and text labels.
- [ ] Show `SettingsSwitchRow(title: '玻璃效果', …)` only when
  `skin == AppSkin.glass`; watch/persist `glassEffectsProvider`.
- [ ] Update skin description and glass description copy per spec §3.1.
- [ ] Tests: all four options present; narrow width no overflow; switch only
  visible for glass; toggling writes `glass_effects`; commit.

---

### Task 6: Library, reader chrome and Android phone chrome

**Files:**
- `lib/features/library/library_page.dart` — transparent scaffold in glass;
  category rail wrapped as an inset `AppGlassSurface` (radius 24) with width
  preserved; drawer background glass fallback; selection bar glass; compact
  drawer panel.
- `lib/features/library/widgets/category_rail.dart` — footer transparent in
  glass (outer glass supplies surface).
- `lib/features/library/widgets/library_selection_bar.dart` — glass shell.
- `lib/features/library/widgets/book_tile.dart` — card uses
  `AppGlassSurface(layer: card, plane...: existing values)`; key `book-card`
  preserved on the surface; title family per glass.
- `lib/features/reader/reader_page.dart` — for glass, set
  `Scaffold(backgroundColor: palette.canvas)`; compact full-screen panel
  Material uses glass fallback; docked panels already use `AppPanel`.
- `lib/features/reader/widgets/reader_toolbar.dart` and
  `lib/features/shell/app_title_bar.dart` — glass shell fill/border when glass,
  keeping exact layout and existing values otherwise.
- `lib/features/reader/widgets/overlay_panel.dart` — `AppGlassSurface` in glass.
- `lib/features/reader/widgets/sidebars/*.dart` and
  `lib/features/ai/widgets/ai_panel_side.dart` — inner `Material`/`Container`
  color transparent in glass so the glass panel shows.
- Android worktree only: `lib/features/reader/widgets/phone_reader_chrome.dart`
  — top/bottom bars use glass shell fill/border when glass (commit on
  `android` after sync).

Tests: update `app_skin_components_test.dart`, `reader_chrome_skin_test.dart`,
`p2_secondary_surfaces_skin_test.dart` to branch on `spec.glass != null` and
check `AppGlassSurface` for glass while preserving existing assertions for the
other three skins. Add a glass presence test.

---

### Task 7: Overlays, AI, settings sections, search, annotations

**Files:**
- `lib/core/widgets/app_panel.dart` — `AppGlassSurface` (shell, blur false).
- `lib/core/widgets/app_overlay.dart` — `AppDialog`, menu/sheet shells use
  `AppGlassSurface(layer: shell, blur: true, planeColor: appOverlayColor,
  planeBorderColor: appOverlayBorder)` in glass; title token.
- `lib/features/ai/widgets/result_card.dart`, `message_bubble.dart`,
  `lib/features/annotation/widgets/floating_toolbar.dart`,
  `note_composer.dart`, `note_popup.dart` — glass shells for overlays; long
  text keeps an opaque child background.
- `lib/features/settings/widgets/settings_widgets.dart` — `SettingsSection`
  card layer glass; `SettingsSection` title token.
- `lib/features/search/search_page.dart` — transparent scaffold (theme does it)
  and glass search/result surfaces where applicable.
- `lib/features/ai/pages/ai_conversations_page.dart` — its own `Material`
  background transparent in glass (theme backdrop shows).
- `test/appearance_section_test.dart`, `ai_surfaces_skin_test.dart`,
  `annotation_surfaces_skin_test.dart`, `settings_skin_test.dart`,
  `empty_loading_skin_test.dart`, `theme_components_test.dart` — update
  expectations for glass surfaces / new token fields.

- [ ] Run focused widget tests after each surface group.
- [ ] Commit each coherent group.

---

### Task 8: Contrast, screenshots, docs and full gates

**Files:**
- Create: `test/glass_contrast_test.dart` computing WCAG ratios from token
  values and asserting ≥ 4.5 for normal text and ≥ 3.0 for large text/UI on
  worst-case aura composites.
- Modify: `scripts/visual/skin_screenshots_test.dart` and
  `scripts/render_skin_screenshots.sh` — load `ZhiYueKai`, iterate four skins,
  output 16 PNGs (`build/screenshots/`), never commit PNGs.
- Modify: `README.md`, `docs/PRODUCT.md`, `docs/design/skins/README.md`,
  old specs (`2026-12-25-app-skins-design.md`,
  `2026-12-26-ui-unification-design.md`) with an addendum pointing at spec
  `2026-12-27-glass-skin-design.md`; update this spec status to implemented
  with results; `docs/DEVELOPMENT.md` font regeneration note.
- [ ] Run `flutter analyze --no-pub`, full `flutter test --no-pub`, and
  `scripts/render_skin_screenshots.sh`; inspect at least one glass screenshot.
- [ ] Commit docs and screenshot harness, then commit `docs: record glass skin
  delivery` after implementation is verified.

---

### Task 9: Sync, build, device verification

- [ ] On `main`, full gates pass and tree clean.
- [ ] On `android` worktree: `bash scripts/sync-from-main.sh main`, then modify
  the Android-owned `phone_reader_chrome.dart` to read glass tokens; run
  Android `flutter analyze --no-pub` and full tests; commit the Android chrome
  change and any doc note.
- [ ] Build Linux AppImage (`scripts/build_retain_bundle.sh 1.1.0` with
  `RBWA_OCR_MODELS_SRC=...`, `ZHIYUE_SKIP_LAUNCHER=1`).
- [ ] Build Android release APK with JDK 21 env prefix; install on
  `192.168.1.7:43117`; verify glass light/dark, glass switch on/off, library,
  reader, settings, AI, search, dialogs, back/rotation, and reading pages
  remain opaque; record observations.
- [ ] Verify AppImage/APK signatures/versions; copy artifacts to `dist/`.
- [ ] Update spec status and progress ledger; final summary to user.
