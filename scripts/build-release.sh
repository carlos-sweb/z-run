#!/usr/bin/env bash
set -euo pipefail

# Cross-compiles z-run locally on this machine for all supported Zig 0.17 targets.
# Nothing is compiled on GitHub Actions — upload the generated dist/ artifacts
# directly with `gh release create`.
#
# Usage:
#   cd ~/z-run && bash scripts/build-release.sh

VERSION="$(grep 'pub const version' src/zrun.zig | sed -E 's/.*"([^"]+)".*/\1/')"
TAG="v${VERSION}"
DIST_DIR="dist/${TAG}"

# All 64-bit POSIX targets supported by Zig 0.17 std.Io.fiber + z-run
# (static musl on Linux so binaries run on any distro regardless of glibc).
TARGETS=(
  "x86_64-linux-musl"
  "aarch64-linux-musl"
  "riscv64-linux-musl"
  "aarch64-macos"
  "x86_64-macos"
  "x86_64-freebsd"
  "aarch64-freebsd"
)

rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

echo "=== Building z-run ${TAG} locally (${#TARGETS[@]} targets, ReleaseFast) ==="

BUILT=()
FAILED=()

for target in "${TARGETS[@]}"; do
  echo ""
  echo "--> Building ${target}..."
  PREFIX="${DIST_DIR}/stage-${target}"
  if zig build install \
      -Dtarget="${target}" \
      -Doptimize=ReleaseFast \
      --prefix "${PREFIX}"; then
    ARCHIVE="${DIST_DIR}/z-run-${target}.tar.gz"
    tar -czf "${ARCHIVE}" -C "${PREFIX}/bin" z-run
    SIZE="$(du -h "${ARCHIVE}" | awk '{print $1}')"
    echo "    OK: ${ARCHIVE} (${SIZE})"
    BUILT+=("${target}")
  else
    echo "    SKIP/FAIL: ${target}"
    FAILED+=("${target}")
  fi
  rm -rf "${PREFIX}"
done

echo ""
echo "=== Generating SHA256SUMS.txt ==="
(
  cd "$DIST_DIR"
  sha256sum z-run-*.tar.gz > SHA256SUMS.txt
)
cat "${DIST_DIR}/SHA256SUMS.txt"

echo ""
echo "=== Summary ==="
echo "Built (${#BUILT[@]}): ${BUILT[*]}"
if [ "${#FAILED[@]}" -gt 0 ]; then
  echo "Failed (${#FAILED[@]}): ${FAILED[*]}"
fi

echo ""
echo "To publish to GitHub Releases (no CI build):"
echo "  gh release create ${TAG} ${DIST_DIR}/z-run-*.tar.gz ${DIST_DIR}/SHA256SUMS.txt \\"
echo "    --title \"z-run ${TAG}\" --generate-notes"
