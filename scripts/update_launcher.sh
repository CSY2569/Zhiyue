#!/usr/bin/env bash
# Point the desktop / rofi launcher at the newest packaged AppImage.
#
# Usage:
#   scripts/update_launcher.sh <path-to-appimage>   # after a build
#   scripts/update_launcher.sh                      # newest dist/*-retainpdf-*.AppImage
#
# The launcher chain has two links:
#   ~/AppImage/ZhiYue-retainpdf.AppImage   (stable name)
#       -> dist/ZhiYue-<ver>-retainpdf-x86_64.AppImage
#   ~/.local/share/applications/zhiyue.desktop  Exec/TryExec -> that stable link
#
# The link name never changes, so a version bump needs no desktop-file edit:
# re-running this script (or building with build_retain_bundle.sh) repoints it
# at the new package. Called automatically by build_retain_bundle.sh.
#
# Overrides (tests / non-standard layouts):
#   ZHIYUE_LAUNCHER_LINK   stable link path    (default ~/AppImage/ZhiYue-retainpdf.AppImage)
#   ZHIYUE_DESKTOP_FILE    desktop entry path  (default ~/.local/share/applications/zhiyue.desktop)
# Exits non-zero when $HOME is not writable (e.g. a sandboxed build).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DIST="$PROJECT_ROOT/dist"

if [ $# -ge 1 ] && [ -n "${1:-}" ]; then
  TARGET="$1"
else
  TARGET="$(ls -1t "$DIST"/ZhiYue-*-retainpdf-*.AppImage 2>/dev/null | head -n 1 || true)"
fi
[ -n "${TARGET:-}" ] || {
  echo "update_launcher: no retainpdf AppImage found in $DIST" >&2
  exit 1
}
[ -f "$TARGET" ] || { echo "update_launcher: no such file: $TARGET" >&2; exit 1; }
TARGET="$(readlink -f "$TARGET")"

LINK="${ZHIYUE_LAUNCHER_LINK:-$HOME/AppImage/ZhiYue-retainpdf.AppImage}"
DESKTOP="${ZHIYUE_DESKTOP_FILE:-$HOME/.local/share/applications/zhiyue.desktop}"

mkdir -p "$(dirname "$LINK")" "$(dirname "$DESKTOP")" 2>/dev/null || {
  echo "update_launcher: cannot create directories under $HOME (read-only?)" >&2
  exit 1
}
ln -sfn "$TARGET" "$LINK"

# Keep the desktop entry pointing at the stable link. Exec/TryExec are
# rewritten in place; a fresh entry is generated when none exists. The path is
# quoted when it contains spaces (desktop-file Exec syntax).
python3 - "$DESKTOP" "$LINK" <<'PY'
import pathlib, sys

desktop, link = pathlib.Path(sys.argv[1]), sys.argv[2]
exe = f'"{link}"' if " " in link else link
if desktop.exists():
    lines = desktop.read_text(encoding="utf-8").splitlines()
    out, has_exec, has_try = [], False, False
    for ln in lines:
        if ln.startswith("Exec="):
            out.append(f"Exec={exe} %U")
            has_exec = True
        elif ln.startswith("TryExec="):
            out.append(f"TryExec={exe}")
            has_try = True
        else:
            out.append(ln)
    if not has_exec:
        out.append(f"Exec={exe} %U")
    if not has_try:
        out.append(f"TryExec={exe}")
else:
    out = [
        "[Desktop Entry]",
        "Type=Application",
        "Version=1.0",
        "Name=智阅",
        "Name[zh_CN]=智阅",
        "GenericName=PDF / Image Reader",
        "Comment=ZhiYue - AI-powered local PDF/image reader",
        "Comment[zh_CN]=带 AI 的本地 PDF/图片阅读器",
        f"Exec={exe} %U",
        f"TryExec={exe}",
        "Icon=zhiyue",
        "Terminal=false",
        "Categories=Office;Viewer;",
        "Keywords=pdf;reader;ocr;ai;book;zhiyue;",
        "MimeType=application/pdf;image/png;image/jpeg;image/webp;image/bmp;image/gif;image/tiff;",
        "StartupNotify=true",
        "StartupWMClass=com.zhiyue.app",
    ]
desktop.write_text("\n".join(out) + "\n", encoding="utf-8")
PY

# Refresh the MIME/launch cache when the tool exists (optional).
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$(dirname "$DESKTOP")" >/dev/null 2>&1 || true
fi

echo "launcher -> $TARGET"
