#!/usr/bin/env bash
# Assemble the RetainPDF translation engine for WINDOWS, from a Linux host.
#
# Produces engine-dev/retainpdf-win/ with the layout the Rust side expects
# (<exe dir>/retainpdf, see rust/src/translate/engine.rs):
#   python/python.exe        Windows CPython 3.11 (embeddable)
#   site-packages/           pipeline + pinned deps (win_amd64 wheels)
#   bin/typst.exe            Typst CLI for Windows
#   fonts/ typst-packages/   inherited from the Linux engine skeleton
#   engine.json              manifest
#
# Four things make this non-obvious; each is handled below with a comment:
#   1. python.org and files.pythonhosted.org are unreachable here -> mirrors
#   2. GitHub release assets truncate behind China proxies -> resume with -C -
#   3. wheels must be resolved FOR WINDOWS while running on Linux
#      (uv --python-platform) -- cross-platform, no VM needed
#   4. the embeddable CPython ships pythonXY._pth, which puts the interpreter
#      in ISOLATED mode and silently ignores PYTHONPATH -> delete it, or the
#      Rust side's runtime_env() cannot inject site-packages
#
# Overrides:
#   RBWA_OUT                 output dir (default <repo>/engine-dev/retainpdf-win)
#   RBWA_LINUX_ENGINE        skeleton to borrow fonts/typst-packages from
#                            (default <repo>/engine-dev/retainpdf)
#   RBWA_PY_MIRROR           CPython embeddable mirror base
#   RBWA_PYPI_INDEX          PyPI index (default Aliyun)
#   RBWA_GH_PROXY            GitHub proxy prefix for the Typst asset
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${RBWA_OUT:-$REPO_ROOT/engine-dev/retainpdf-win}"
LINUX_ENGINE="${RBWA_LINUX_ENGINE:-$REPO_ROOT/engine-dev/retainpdf}"
PY_VER="3.11.9"
PY_MIRROR="${RBWA_PY_MIRROR:-https://mirrors.huaweicloud.com/python/$PY_VER}"
PYPI_INDEX="${RBWA_PYPI_INDEX:-https://mirrors.aliyun.com/pypi/simple/}"
GH_PROXY="${RBWA_GH_PROXY:-https://gh-proxy.com/}"
MODEL_SET_VERSION="${RBWA_MODEL_SET_VERSION:-ppocrv4-v3.9.0}"
TYPST_ZIP="typst-x86_64-pc-windows-msvc.zip"
TYPST_URL="${GH_PROXY}https://github.com/typst/typst/releases/latest/download/$TYPST_ZIP"

log() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

command -v uv >/dev/null || die 'uv not found (needed to resolve Windows wheels on Linux)'
[ -d "$LINUX_ENGINE" ] || die "Linux engine skeleton not found at $LINUX_ENGINE — run scripts/build_retain_engine.sh first (it supplies fonts/ and typst-packages/)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

log "1/5 Windows CPython $PY_VER (embeddable)"
# python.org is unreachable from this network; the Huawei mirror carries the
# same official embeddable archive.
curl -fsSL --retry 3 -o "$WORK/py.zip" "$PY_MIRROR/python-$PY_VER-embed-amd64.zip" \
  || die 'failed to download the embeddable CPython'
rm -rf "$OUT/python" && mkdir -p "$OUT/python"
unzip -q "$WORK/py.zip" -d "$OUT/python"
[ -f "$OUT/python/python.exe" ] || die 'python.exe missing from the archive'

log "2/5 site-packages (win_amd64 wheels, resolved on Linux)"
# --python-platform lets uv resolve and unpack WINDOWS wheels while running on
# Linux: no VM, no cross-compiler. Versions mirror the pipeline's pins.
rm -rf "$OUT/site-packages" && mkdir -p "$OUT/site-packages"
UV_INDEX_URL="$PYPI_INDEX" UV_HTTP_TIMEOUT=180 \
uv pip install --target "$OUT/site-packages" \
  --python-platform x86_64-pc-windows-msvc --python-version 3.11 \
  "Pillow==10.4.0" "PyMuPDF==1.26.5" "pikepdf==10.13.0.post1" \
  "requests==2.32.5" "urllib3==2.5.0"
UV_INDEX_URL="$PYPI_INDEX" UV_HTTP_TIMEOUT=180 \
uv pip install --target "$OUT/site-packages" --no-deps \
  --python-platform x86_64-pc-windows-msvc --python-version 3.11 \
  "$REPO_ROOT/third_party/retainpdf/pipeline"

log "3/5 Typst CLI for Windows"
# Proxied GitHub releases truncate large assets mid-stream here; loop with
# -C - until the byte count stops growing, then verify it is a real zip.
rm -f "$WORK/typst.zip"
for _ in 1 2 3 4 5; do
  before=$(stat -c%s "$WORK/typst.zip" 2>/dev/null || echo 0)
  curl -sL -C - --max-time 300 -o "$WORK/typst.zip" "$TYPST_URL" || true
  after=$(stat -c%s "$WORK/typst.zip" 2>/dev/null || echo 0)
  [ "$after" -le "$before" ] && break
done
[ "$(head -c 2 "$WORK/typst.zip" 2>/dev/null || true)" = "PK" ] || die 'typst zip is not a valid archive (truncated?)'
rm -rf "$WORK/typst" && mkdir -p "$WORK/typst"
unzip -q "$WORK/typst.zip" -d "$WORK/typst"
TYPST_EXE=$(find "$WORK/typst" -iname 'typst.exe' | head -1)
[ -n "$TYPST_EXE" ] || die 'typst.exe not found in the archive'
mkdir -p "$OUT/bin" && cp "$TYPST_EXE" "$OUT/bin/typst.exe"

log "4/5 fonts + typst-packages (from the Linux engine skeleton)"
for d in fonts typst-packages; do
  [ -d "$LINUX_ENGINE/$d" ] && cp -a "$LINUX_ENGINE/$d" "$OUT/"
done

log "5/5 remove pythonXY._pth (isolated mode breaks PYTHONPATH)"
# THE trap: with _pth present the interpreter ignores PYTHONPATH entirely.
# Symptoms look like broken wheels (python.exe runs, typst works, cargo check
# passes, yet every import fails). Removing it restores normal path handling;
# the stdlib still comes from python311.zip.
rm -f "$OUT"/python/python*._pth

log 'writing engine.json'
python3 - "$OUT" "$MODEL_SET_VERSION" <<'PY'
import json, os, sys
root, version = sys.argv[1], sys.argv[2]
size = 0
for dirpath, _, files in os.walk(root):
    for f in files:
        try: size += os.path.getsize(os.path.join(dirpath, f))
        except OSError: pass
manifest = {
    'retainpdf_pipeline': '4.2.6',
    'upstream_commit': 'd365ed866f3e9561003cdd8292b81ba097e6d389',
    'platform': 'windows-x86_64',
    'bundled': False,
    'size_bytes': size,
}
open(os.path.join(root, 'engine.json'), 'w', encoding='utf-8').write(json.dumps(manifest, indent=2) + chr(10))
print('  size_bytes =', size)
PY

log "done: $OUT"
echo 'Self-check on WINDOWS (this script cannot run it):'
echo '  set PYTHONPATH=<engine>\\site-packages'
echo '  python\\python.exe -c "import pymupdf,pikepdf,PIL,lxml; print(1)"'
echo '  bin\\typst.exe --version'
