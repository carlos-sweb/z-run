#!/usr/bin/env bash
set -euo pipefail

# Benchmark build time & runtime perf across linking modes:
#   bash examples/sdk_fast_build/bench_build.sh           # default: static (.a)
#   bash examples/sdk_fast_build/bench_build.sh static    # static libzrun.a
#   bash examples/sdk_fast_build/bench_build.sh dynamic   # dynamic libzrun.so
#   bash examples/sdk_fast_build/bench_build.sh source    # full build from source
#   bash examples/sdk_fast_build/bench_build.sh both      # static (.a) + dynamic (.so)

MODE="${1:-static}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LIB_DIR="$ROOT/zig-out/lib"
LIB_A="$LIB_DIR/libzrun.a"
LIB_SO="$LIB_DIR/libzrun.so"
SDK="$ROOT/zig-out/sdk/zrun_sdk.zig"
SRC="$ROOT/examples/sdk_fast_build/main.zig"

run_static() {
  if [[ ! -f "$LIB_A" ]]; then
    echo "Build static lib first: cd $ROOT && zig build lib -Doptimize=ReleaseFast" >&2
    exit 1
  fi
  local out="/tmp/zrun-sdk-static"
  rm -f "$out"
  echo "=== [static] libzrun.a size: $(du -h "$LIB_A" | awk '{print $1}') ==="
  time zig build-exe \
    -OReleaseFast -fstrip \
    --dep zrun_sdk \
    -Mroot="$SRC" \
    -Mzrun_sdk="$SDK" \
    "$LIB_A" \
    -femit-bin="$out"
  "$out"
  echo ""
}

run_dynamic() {
  if [[ ! -f "$LIB_SO" ]]; then
    echo "Build dynamic lib first: cd $ROOT && zig build lib -Dlinkage=both -Doptimize=ReleaseFast" >&2
    exit 1
  fi
  local out="/tmp/zrun-sdk-dynamic"
  rm -f "$out"
  echo "=== [dynamic] libzrun.so size: $(du -h "$LIB_SO" | awk '{print $1}') ==="
  time zig build-exe \
    -OReleaseFast -fstrip \
    -lc \
    --dep zrun_sdk \
    -Mroot="$SRC" \
    -Mzrun_sdk="$SDK" \
    "$LIB_SO" \
    -rpath "$LIB_DIR" \
    -femit-bin="$out"
  "$out"
  echo ""
}

run_source() {
  echo "=== [source] full build from scratch (zig build example-advanced -Doptimize=ReleaseFast) ==="
  (cd "$ROOT" && time zig build example-advanced -Doptimize=ReleaseFast)
  "$ROOT/zig-out/bin/native-advanced-demo"
  echo ""
}

case "$MODE" in
  static)  run_static ;;
  dynamic) run_dynamic ;;
  both)    run_static; run_dynamic ;;
  source)  run_source ;;
  all)     run_static; run_dynamic; run_source ;;
  *)
    echo "Usage: $0 [static|dynamic|both|source|all]" >&2
    exit 1
    ;;
esac
