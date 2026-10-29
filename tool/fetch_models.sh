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

# remote path (relative to $BASE) | sha256 (pinned 2026-10-29)
FILES=(
  "feature-extractors/discogs-effnet/discogs-effnet-bsdynamic-1.onnx|a280825b334797cf677939db8cd5762c0392aedd0ca6415dbc1cd083f045e43c"
  "feature-extractors/discogs-effnet/discogs-effnet-bsdynamic-1.json|a2e85b2e7372d5f8e0f35bdd6aeae1139f101087d183d0b2fb60b0ea0f01a0ff"
  "feature-extractors/musicnn/msd-musicnn-1.onnx|49668ffec47e52e94b96f45930bb46a28a1368d4bdfb5c05378fa834aca616e1"
  "feature-extractors/musicnn/msd-musicnn-1.json|8e6b3b509f0610c0e65dce467fd459d6777509388eaddb13ed138d8ac1341ffe"
  "classification-heads/mood_happy/mood_happy-discogs-effnet-1.onnx|0ca322819ef137b4b87e9866bffe7370a630e6f1165184ec106326cef6f81e06"
  "classification-heads/mood_happy/mood_happy-discogs-effnet-1.json|ed4601bc396b23367d29cf45aa327366cdfdbd3e2baeb7a3f7893237f1ffd9e6"
  "classification-heads/mood_sad/mood_sad-discogs-effnet-1.onnx|1a50d11c23181bdfdeabc7d6032a2dad829dfc19c3776d2ee57ef1724cb08805"
  "classification-heads/mood_sad/mood_sad-discogs-effnet-1.json|7f2c00099ad8255af33e43ab77d1ac2c86a1dd9f46d3e5ea2a9a52246f5033d9"
  "classification-heads/mood_relaxed/mood_relaxed-discogs-effnet-1.onnx|8ba6515a1e5943a72b3b475e3a25fc7a2ff04142c3eaa6aa0716fca371efdfff"
  "classification-heads/mood_relaxed/mood_relaxed-discogs-effnet-1.json|86c0fe1c2c6d49bf08537bc2d3a602204feaede011ed119c1fc6c36270f60e6a"
  "classification-heads/mood_aggressive/mood_aggressive-discogs-effnet-1.onnx|de36550b5d1660791ad732ed6de6ebfdc3e65dcf50b928b2578ddf103dbfb400"
  "classification-heads/mood_aggressive/mood_aggressive-discogs-effnet-1.json|81773e95d78db1b93283d73b2d06344d1ff79685b57d9428a40d47fdfcf537b8"
  "classification-heads/mood_party/mood_party-discogs-effnet-1.onnx|c50ac2106ec2f209dd04ad48756582df0e3f3512235310d1a4a3fcc453745f04"
  "classification-heads/mood_party/mood_party-discogs-effnet-1.json|a7f15c6e05db7c3e9226646a87162ebb9cc00aea8bdbbc910aedafa7f4a8fdfb"
  "classification-heads/danceability/danceability-discogs-effnet-1.onnx|9ce9b8c44f1dd5df5ffc124e5d41d67acf254232c1b90c7e057e079ab7cead73"
  "classification-heads/danceability/danceability-discogs-effnet-1.json|589e61dc05f0d7935be4b5fa7ab4341e5dc7cfecc6898f83503558564790cd75"
  "classification-heads/mood_acoustic/mood_acoustic-discogs-effnet-1.onnx|56b02abf772b9c1cf528e4d6521d6e09515cedccce47895ee5de8de33fbdf848"
  "classification-heads/mood_acoustic/mood_acoustic-discogs-effnet-1.json|45f61055d1d87d5e7f8a413b06b57eca20c3af1a23cf8912e0d916422e5207e1"
  "classification-heads/mood_electronic/mood_electronic-discogs-effnet-1.onnx|4cc09140d5b078cf39e55975a23cba813e6bd4014092b78e8c415fa32a382149"
  "classification-heads/mood_electronic/mood_electronic-discogs-effnet-1.json|150c21220b7f383868b60e495163498dbabfc4f73d4d1804f525ef352f2897b9"
  "classification-heads/voice_instrumental/voice_instrumental-discogs-effnet-1.onnx|20155e4c439714b0c45c08644b73c8e12d9dccb173bd4ab9934bf1e5aee837ca"
  "classification-heads/voice_instrumental/voice_instrumental-discogs-effnet-1.json|43ac2c3b055dfaed20f6232e0f10636c287f1c5a6e5bd02c5585860031964c8f"
  "classification-heads/mtg_jamendo_moodtheme/mtg_jamendo_moodtheme-discogs-effnet-1.onnx|7d6270acaa5f4bba4b115a0d6849aca05ed6bd153dcb6d9da4f6ab9f99ef10ff"
  "classification-heads/mtg_jamendo_moodtheme/mtg_jamendo_moodtheme-discogs-effnet-1.json|d62cd90263e4d613fa7fcce7a831e339450394794af63685f96e065c1a896ab0"
  # Arousal/valence: Essentia publishes no Discogs-EffNet A/V head, only MusiCNN/VGGish ones.
  "classification-heads/deam/deam-msd-musicnn-2.onnx|2cb8f33f188d73fcb651f7c065b049959166c7852f454a59c13e66fe2c092bde"
  "classification-heads/deam/deam-msd-musicnn-2.json|079df8d538d093ba35c34b7fbee01ff2773c4469be5281520f55d585295a3c58"
  "classification-heads/emomusic/emomusic-msd-musicnn-2.onnx|f9e6ac891f07c30d8b8d53b93a760f9bd0c7c45686241b5a4386ce34cda66407"
  "classification-heads/emomusic/emomusic-msd-musicnn-2.json|fe393417b709080582201f15624460882702d596b534344d00f7a256db87c5a8"
)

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
