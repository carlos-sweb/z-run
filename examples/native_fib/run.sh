#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEMO="$ROOT/zig-out/bin/native-fib-demo"
ZRUN="$ROOT/zig-out/bin/z-run"
SCRIPT="$ROOT/examples/native_fib/bench_js.js"

if [[ ! -x "$DEMO" ]]; then
  echo "Build first: cd $ROOT && zig build example-fib -Doptimize=ReleaseFast" >&2
  exit 1
fi

echo "=== Fibonacci Benchmark (median of 7 runs, ReleaseFast) ==="
"$DEMO"
command -v bun  >/dev/null && bun  "$SCRIPT" "bun (pure JS)"
command -v node >/dev/null && node "$SCRIPT" "node (pure JS)"
if [[ -x "$ZRUN" ]]; then
  "$ZRUN" "$SCRIPT" "z-run (pure JS)"
fi
