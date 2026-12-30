#!/usr/bin/env bash
set -euo pipefail

MODELS_DIR="${1:-$HOME/Library/Application Support/Ava/Models}"
mkdir -p "$MODELS_DIR"

BASE_URL="https://raw.githubusercontent.com/dkaraush/tinyasr/HEAD/models"
HF_FALLBACK="https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models"

FILES=(
  "silero_vad.onnx"
  "tinypar.tpar"
  "tinylid.bin"
  "fa.tzf"
  "en-ru-uk.tzf"
)

download_one() {
  local name="$1"
  local dest="$MODELS_DIR/$name"
  if [[ -f "$dest" && -s "$dest" ]]; then
    echo "[skip] $name already exists ($(du -h "$dest" | awk '{print $1}'))"
    return 0
  fi
  local tmp_gz="$MODELS_DIR/.${name}.gz.part"
  local tmp_out="$MODELS_DIR/.${name}.part"
  echo "[download] $name.gz ..."
  if ! curl -fL --retry 3 --retry-delay 2 -sS "$BASE_URL/${name}.gz" -o "$tmp_gz"; then
    echo "[fallback] Trying HuggingFace mirror for $name.gz ..."
    curl -fL --retry 3 --retry-delay 2 -sS "$HF_FALLBACK/${name}.gz" -o "$tmp_gz"
  fi
  echo "[unpack] $name ..."
  gzip -dc "$tmp_gz" > "$tmp_out"
  mv "$tmp_out" "$dest"
  rm -f "$tmp_gz"
  echo "[done] $name ($(du -h "$dest" | awk '{print $1}'))"
}

for f in "${FILES[@]}"; do
  download_one "$f"
done

echo "All default TinyASR models ready in: $MODELS_DIR"
ls -lh "$MODELS_DIR"
