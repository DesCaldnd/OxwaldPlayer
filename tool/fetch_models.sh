#!/usr/bin/env bash
# Downloads the Essentia (MTG-UPF) mood models used by the on-device embedder (spec §7),
# verifies pinned sha256 hashes, shrinks them (fp16 weight storage, fp32 compute) and writes
# app/assets/models/{*.onnx,manifest.json}. See docs/ml/MODELS.md.
#
#   tool/fetch_models.sh            # fetch + convert + manifest
#   tool/fetch_models.sh --bench    # ... and measure ONNX Runtime CPU latency for a 10 s fragment
#
# Env: MODELS_CACHE (raw downloads, default ~/.cache/oxwald-models),
#      ML_VENV (python venv with onnx/onnxruntime, default /opt/sdk/mlvenv; created if missing).
# Models are licensed CC BY-NC-SA 4.0 (https://essentia.upf.edu/models/LICENSE).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/app/assets/models"
CACHE="${MODELS_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/oxwald-models}"
VENV="${ML_VENV:-/opt/sdk/mlvenv}"
BASE="https://essentia.upf.edu/models"
BENCH=0
[ "${1:-}" = "--bench" ] && BENCH=1

# Remote path (relative to $BASE) and SHA-256, pinned 2026-10-29.
mapfile -t FILES < "$ROOT/tool/ml/model_sources.txt"

mkdir -p "$CACHE" "$OUT"
for entry in "${FILES[@]}"; do
  rel="${entry%%|*}"; sha="${entry##*|}"; f="$CACHE/$(basename "$rel")"
  if [ -f "$f" ] && echo "$sha  $f" | sha256sum -c --status; then continue; fi
  echo "download $rel"
  curl -fsSL --retry 3 -o "$f.part" "$BASE/$rel"
  if ! echo "$sha  $f.part" | sha256sum -c --status; then
    echo "sha256 mismatch for $rel (got $(sha256sum "$f.part" | cut -d' ' -f1))" >&2
    rm -f "$f.part"; exit 1
  fi
  mv "$f.part" "$f"
done
echo "all ${#FILES[@]} source files verified in $CACHE"

if [ ! -x "$VENV/bin/python" ]; then
  echo "creating venv $VENV"
  python3 -m venv "$VENV"
  "$VENV/bin/pip" install -q "onnx==1.23.2" "onnxruntime==1.31.1" "numpy>=2"
fi
"$VENV/bin/python" -c "import onnx, onnxruntime, numpy" 2>/dev/null \
  || "$VENV/bin/pip" install -q "onnx==1.23.2" "onnxruntime==1.31.1" "numpy>=2"

"$VENV/bin/python" "$ROOT/tool/ml/prepare_models.py" --src "$CACHE" --out "$OUT"
[ "$BENCH" = 1 ] && "$VENV/bin/python" "$ROOT/tool/ml/bench_models.py" --models "$OUT"
ls -l "$OUT"
du -cb "$OUT"/*.onnx | tail -1 | awk '{printf "total onnx: %.2f MB\n", $1/1e6}'
