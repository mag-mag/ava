#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TINYASR_DIR="$ROOT/Vendor/tinyasr"
LIB_DIR="$ROOT/Vendor/lib"
INCLUDE_DIR="$ROOT/Sources/CTinyASR/include"

mkdir -p "$ROOT/Vendor" "$LIB_DIR" "$INCLUDE_DIR"

if [[ ! -f "$TINYASR_DIR/Cargo.toml" ]]; then
  echo "Sparse-cloning dkaraush/tinyasr source..."
  rm -rf "$TINYASR_DIR"
  git clone --filter=blob:none --no-checkout --depth 1 https://github.com/dkaraush/tinyasr "$TINYASR_DIR"
  (cd "$TINYASR_DIR" && git sparse-checkout set --cone src include Cargo.toml LICENSE README.md && git checkout)
fi

echo "Building libtinyasr.a (release, c-api, native Apple Silicon)..."
(
  cd "$TINYASR_DIR"
  cargo build --release --features c-api
)

cp "$TINYASR_DIR/target/release/libtinyasr.a" "$LIB_DIR/libtinyasr.a"
cp "$TINYASR_DIR/include/tinyasr.h" "$INCLUDE_DIR/tinyasr.h"
cp "$TINYASR_DIR/include/tinylid.h" "$INCLUDE_DIR/tinylid.h"

echo "Built: $LIB_DIR/libtinyasr.a ($(du -h "$LIB_DIR/libtinyasr.a" | awk '{print $1}'))"
