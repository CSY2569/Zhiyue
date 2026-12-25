#!/usr/bin/env bash
# Regenerate the bundled UI serif subset (assets/fonts/ZhiYueSerif-Bold.otf).
#
# Source: third_party/retainpdf/fonts/SourceHanSerifSC-Bold.otf (SIL OFL 1.1,
# see assets/fonts/OFL.txt for the redistributed subset).
# Charset: GB2312 (6763 hanzi + full-width punctuation) + ASCII + general
# punctuation + Latin-1. With the flags below the result is ~2.2MB.
# Tooling: fontTools is a build-time tool only -- not a repository dependency.
# It uses `python3 -m fontTools.subset` when installed, else `uv run --with
# fonttools python -m fontTools.subset`.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SRC="$ROOT/third_party/retainpdf/fonts/SourceHanSerifSC-Bold.otf"
OUT="$ROOT/assets/fonts/ZhiYueSerif-Bold.otf"
CHARS="$ROOT/build/zhizhiyue_chars.txt"
mkdir -p "$(dirname "$OUT")" "$(dirname "$CHARS")"

python3 - "$CHARS" <<'PY'
import sys
out = []
for b1 in range(0xA1, 0xF8):
    for b2 in range(0xA1, 0xFF):
        try:
            out.append(bytes([b1, b2]).decode("gb2312"))
        except UnicodeDecodeError:
            pass
out.append("".join(chr(c) for c in range(0x20, 0x7F)))
out.append("".join(chr(c) for c in range(0x2000, 0x2070)))
out.append("".join(chr(c) for c in range(0x00A0, 0x0100)))
open(sys.argv[1], "w", encoding="utf-8").write("".join(out))
PY

if python3 -c 'import fontTools' 2>/dev/null; then
  RUN=(python3 -m fontTools.subset)
elif command -v uv >/dev/null 2>&1; then
  RUN=(uv run --with fonttools python -m fontTools.subset)
else
  echo "fontTools not available: install it (pip install fonttools) or install uv" >&2
  exit 1
fi

"${RUN[@]}" "$SRC" --text-file="$CHARS" --output-file="$OUT" \
  --layout-features='kern' --no-hinting
ls -la "$OUT"
