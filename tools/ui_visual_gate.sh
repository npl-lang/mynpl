#!/usr/bin/env bash
# Visual quality gate for standalone npl-ui package.
# Requires unmodified `npl` CLI on PATH (or set NPL_CLI).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NPL_CLI="${NPL_CLI:-npl}"
OUT_DIR="${OUT_DIR:-$ROOT/build/gate}"
mkdir -p "$OUT_DIR"

export NPL_NATIVE_PATH="${NPL_NATIVE_PATH:-$ROOT/lib/npl/native}"
export NPL_NATIVE_LINK="${NPL_NATIVE_LINK:-shared}"

render_2x() {
  local tool="$1"
  local out="$2"
  (cd "$ROOT" && "$NPL_CLI" --manifest "$ROOT/examples/ui/package.meta" --locked run "$tool" --headless-ppm-2x "$out")
}

render_2x hello-window "$OUT_DIR/hello_window.ppm"
render_2x log-viewer   "$OUT_DIR/log_viewer.ppm"
render_2x code-editor  "$OUT_DIR/code_editor.ppm"

echo "Font coverage:"
(cd "$ROOT" && "$NPL_CLI" --manifest "$ROOT/lib/npl/ui/core/package.meta" --locked repl lib/npl/ui/core/tests/ui_font_coverage_test.scm)

python3 - "$OUT_DIR" <<'PY'
import sys
from pathlib import Path
from PIL import Image
out = Path(sys.argv[1])
for name in ["hello_window", "log_viewer", "code_editor"]:
    Image.open(out / f"{name}.ppm").save(out / f"{name}_2x.png")
PY

NPL_GATE_SKIP_MISSING=1 python3 "$ROOT/tools/ui_visual_gate.py" "$OUT_DIR"
