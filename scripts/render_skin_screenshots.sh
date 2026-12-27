#!/usr/bin/env bash
#
# Render the app-skin screenshots (P3) into build/screenshots/.
# The PNGs are never committed -- repository convention (README「仓库约定」).
#
# The harness loads four fonts. ZhiYueSerif ships with the app; the other
# three are read from the dev machine and are not added to the bundle here:
#   * Noto Sans SC  (ZHIYUE_SANS_FONT)   -- extracted from the system
#                                           NotoSansCJK TTC when missing
#   * LucideIcons   (ZHIYUE_LUCIDE_FONT) -- from the pub cache
#   * MaterialIcons (ZHIYUE_MATERIAL_FONT) -- from the Flutter SDK
# Each path can be overridden by the matching environment variable. The script
# only reads these files; it does not add anything to the app bundle.
#
# Usage: scripts/render_skin_screenshots.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

note() {
  printf '%s\n' "$*" >&2
}

# ---------------------------------------------------------------------------
# Flutter SDK (prefer the one that generated .dart_tool/package_config.json)
# ---------------------------------------------------------------------------

flutter_root_from_package_config() {
  local cfg="$ROOT/.dart_tool/package_config.json"
  if [[ ! -f "$cfg" ]]; then
    return 0
  fi
  grep -o '"flutterRoot"[[:space:]]*:[[:space:]]*"file://[^"]*"' "$cfg" \
    | head -n 1 \
    | sed -E 's/.*"file:\/\/([^"]*)"/\1/' \
    || true
}

FLUTTER_BIN=""
if [[ -n "${FLUTTER:-}" ]]; then
  FLUTTER_BIN="$FLUTTER"
else
  sdk_root="$(flutter_root_from_package_config)"
  if [[ -n "$sdk_root" && -x "$sdk_root/bin/flutter" ]]; then
    FLUTTER_BIN="$sdk_root/bin/flutter"
  else
    FLUTTER_BIN="$(command -v flutter || true)"
  fi
fi
if [[ -z "$FLUTTER_BIN" || ! -x "$FLUTTER_BIN" ]]; then
  die "Flutter not found. Put it on PATH or set FLUTTER=/path/to/flutter."
fi
FLUTTER_SDK="$(cd "$(dirname "$FLUTTER_BIN")/.." && pwd)"

if [[ ! -f "$ROOT/.dart_tool/package_config.json" ]]; then
  die "Missing .dart_tool/package_config.json. Run 'flutter pub get' first."
fi

# ---------------------------------------------------------------------------
# Fonts
# ---------------------------------------------------------------------------

# Extract the Simplified Chinese face from a Noto Sans CJK collection.
extract_sc_face() {
  local ttc="$1"
  local dst="$2"
  local script='
import sys

from fontTools.ttLib import TTCollection

src, dst = sys.argv[1], sys.argv[2]
collection = TTCollection(src)
faces = []
target = None
for face in collection.fonts:
    family = face["name"].getDebugName(1) if "name" in face else ""
    faces.append(family)
    if family in ("Noto Sans CJK SC", "Noto Sans SC"):
        target = face
        break
if target is None:
    raise SystemExit(f"No Simplified Chinese face found in {src}; found: {faces}")
target.save(dst)
print(f"Extracted {family} -> {dst}", file=sys.stderr)
'

  if command -v uv >/dev/null 2>&1; then
    if uv run --with fonttools python - "$ttc" "$dst" <<<"$script"; then
      return 0
    fi
    note "uv --with fonttools failed; trying the system python3."
  fi
  if command -v python3 >/dev/null 2>&1 &&
    python3 -c 'import fontTools' >/dev/null 2>&1; then
    if python3 - "$ttc" "$dst" <<<"$script"; then
      return 0
    fi
  fi
  die "Could not extract Noto Sans SC from $ttc. Install fontTools (for example via 'uv run --with fonttools') or set ZHIYUE_SANS_FONT to an existing .otf."
}

resolve_sans_font() {
  local dst="${ZHIYUE_SANS_FONT:-$ROOT/build/NotoSansSC-Regular.otf}"
  if [[ -f "$dst" ]]; then
    printf '%s\n' "$dst"
    return
  fi
  local ttc="${ZHIYUE_NOTO_TTC:-/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc}"
  if [[ ! -f "$ttc" ]]; then
    die "Noto Sans SC font missing at $dst and the source collection missing at $ttc. Set ZHIYUE_SANS_FONT, or set ZHIYUE_NOTO_TTC to a NotoSansCJK TTC."
  fi
  mkdir -p "$(dirname "$dst")"
  note "Extracting the Simplified Chinese face: $ttc -> $dst"
  extract_sc_face "$ttc" "$dst"
  printf '%s\n' "$dst"
}

resolve_lucide_font() {
  if [[ -n "${ZHIYUE_LUCIDE_FONT:-}" ]]; then
    if [[ ! -f "$ZHIYUE_LUCIDE_FONT" ]]; then
      die "ZHIYUE_LUCIDE_FONT points to a missing file: $ZHIYUE_LUCIDE_FONT"
    fi
    printf '%s\n' "$ZHIYUE_LUCIDE_FONT"
    return
  fi

  local candidates=()
  # Exact package root from the resolved package config.
  local cfg="$ROOT/.dart_tool/package_config.json"
  local uri=""
  uri="$(grep -o '"rootUri"[[:space:]]*:[[:space:]]*"[^"]*lucide_flutter[^"]*"' \
    "$cfg" | head -n 1 | sed -E 's/.*"([^"]*)"$/\1/' || true)"
  if [[ "$uri" == file://* ]]; then
    candidates+=("${uri#file://}/assets/lucide.ttf")
  elif [[ -n "$uri" ]]; then
    candidates+=("$ROOT/.dart_tool/$uri/assets/lucide.ttf")
  fi

  local cache_root
  for cache_root in "${PUB_CACHE:-}" "$ROOT/build/pubcache" "${HOME:-}/.pub-cache"; do
    if [[ -n "$cache_root" ]]; then
      candidates+=("$cache_root"/hosted/*/lucide_flutter-*/assets/lucide.ttf)
    fi
  done

  if ((${#candidates[@]} > 0)); then
    local candidate
    for candidate in "${candidates[@]}"; do
      if [[ -f "$candidate" ]]; then
        printf '%s\n' "$candidate"
        return
      fi
    done
  fi
  die "Lucide icon font not found. Run 'flutter pub get', or set ZHIYUE_LUCIDE_FONT=/path/to/lucide.ttf."
}

resolve_material_font() {
  if [[ -n "${ZHIYUE_MATERIAL_FONT:-}" ]]; then
    if [[ ! -f "$ZHIYUE_MATERIAL_FONT" ]]; then
      die "ZHIYUE_MATERIAL_FONT points to a missing file: $ZHIYUE_MATERIAL_FONT"
    fi
    printf '%s\n' "$ZHIYUE_MATERIAL_FONT"
    return
  fi
  local candidate="$FLUTTER_SDK/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf"
  if [[ ! -f "$candidate" ]]; then
    die "MaterialIcons font not found at $candidate. Set ZHIYUE_MATERIAL_FONT."
  fi
  printf '%s\n' "$candidate"
}

SANS_FONT="$(resolve_sans_font)"
LUCIDE_FONT="$(resolve_lucide_font)"
MATERIAL_FONT="$(resolve_material_font)"

export ZHIYUE_SANS_FONT="$SANS_FONT"
export ZHIYUE_LUCIDE_FONT="$LUCIDE_FONT"
export ZHIYUE_MATERIAL_FONT="$MATERIAL_FONT"

note "flutter:  $FLUTTER_BIN"
note "sans:     $SANS_FONT"
note "lucide:   $LUCIDE_FONT"
note "material: $MATERIAL_FONT"
note "Rendering 12 skin screenshots (3 skins x light/dark x library/settings)..."

mkdir -p build/screenshots
# Drop the previous outputs so a missing render cannot be hidden by a stale
# file from an earlier run.
rm -f build/screenshots/library-*.png build/screenshots/settings-*.png

"$FLUTTER_BIN" test --no-pub scripts/visual/skin_screenshots_test.dart

# ---------------------------------------------------------------------------
# The 12 PNGs stay in build/screenshots/ (gitignored): screenshots are never
# committed by repository convention (README「仓库约定」).
# ---------------------------------------------------------------------------

for page in library settings; do
  for skin in editorial graphite warm; do
    for brightness in light dark; do
      name="$page-$skin-$brightness.png"
      if [[ ! -f "build/screenshots/$name" ]]; then
        die "Expected screenshot build/screenshots/$name was not produced."
      fi
    done
  done
done

note "Screenshots written to build/screenshots/ (not committed by design)."
