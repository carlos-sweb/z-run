#!/usr/bin/env bash
set -euo pipefail

# Builds libzrun-core.a + the 5 external plugin libraries, then links them all
# into a single standalone binary and runs the combined pilot.
#
# Usage:
#   bash ~/z-run/examples/plugin_all_pilot/run.sh

H="$HOME"
OUT="/tmp/zrun-all-plugins"

echo "=== Building libzrun-core.a ==="
(cd "$H/z-run" && zig build lib-core -Doptimize=ReleaseFast)

for repo in z-yaml z-toml z-voca z-args z-crypto; do
  echo "=== Building plugin in $repo ==="
  (cd "$H/$repo" && zig build lib -Doptimize=ReleaseFast)
done

echo ""
echo "=== Plugin sizes ==="
ls -lh "$H/z-run/zig-out/lib/libzrun-core.a" \
  "$H/z-yaml/zig-out/lib/libzyaml.a" \
  "$H/z-toml/zig-out/lib/libztoml.a" \
  "$H/z-voca/zig-out/lib/libzvoca.a" \
  "$H/z-args/zig-out/lib/libzargs.a" \
  "$H/z-crypto/zig-out/lib/libzcrypto.a" | awk '{print $5, $9}'

echo ""
echo "=== Linking combined binary ==="
time zig build-exe -OReleaseFast -fstrip --dep zrun_sdk \
  -Mroot="$H/z-run/examples/plugin_all_pilot/main.zig" \
  -Mzrun_sdk="$H/z-run/zig-out/sdk/zrun_sdk.zig" \
  "$H/z-run/zig-out/lib/libzrun-core.a" \
  "$H/z-yaml/zig-out/lib/libzyaml.a" \
  "$H/z-toml/zig-out/lib/libztoml.a" \
  "$H/z-voca/zig-out/lib/libzvoca.a" \
  "$H/z-args/zig-out/lib/libzargs.a" \
  "$H/z-crypto/zig-out/lib/libzcrypto.a" \
  -femit-bin="$OUT"

echo ""
ls -lh "$OUT" | awk '{print "Binary size:", $5}'
echo ""
"$OUT"
