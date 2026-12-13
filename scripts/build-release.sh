#!/usr/bin/env bash
set -euo pipefail

# Cross-compiles z-run CLI binaries, full static SDKs (libzrun.a), AND minimal
# core SDKs (libzrun-core.a for plugins) locally on this machine for all 7
# supported Zig 0.17 targets. Nothing is compiled on GitHub Actions — upload the
# generated dist/ artifacts directly with `gh release create`.
#
# Usage:
#   cd ~/z-run && bash scripts/build-release.sh

VERSION="$(grep 'pub const version' src/zrun.zig | sed -E 's/.*"([^"]+)".*/\1/')"
TAG="v${VERSION}"
DIST_DIR="dist/${TAG}"

ZREGEX_VERSION="${ZREGEX_VERSION:-1.0.1}"
ZREGEX_LOCAL_DIST="${ZREGEX_LOCAL_DIST:-../z-regex/dist/v${ZREGEX_VERSION}}"
ZREGEX_CACHE_ROOT="${HOME}/.z-run/cache/zregex-v${ZREGEX_VERSION}"

resolve_zregex_sdk() {
  local target="$1"
  if [ "${ZRUN_REGEX_FROM_SOURCE:-0}" = "1" ]; then
    return 1
  fi
  local dest="${ZREGEX_CACHE_ROOT}/${target}"
  local local_tar="${ZREGEX_LOCAL_DIST}/libzregex-${target}.tar.gz"
  if [ -f "${local_tar}" ]; then
    rm -rf "${dest}"
    mkdir -p "${dest}"
    tar -xzf "${local_tar}" -C "${dest}"
    printf '%s' "${dest}"
    return 0
  fi
  if [ -f "${dest}/lib/libzregex.a" ] && [ -f "${dest}/sdk/zregex_sdk.zig" ]; then
    printf '%s' "${dest}"
    return 0
  fi
  local url="https://github.com/carlos-sweb/z-regex/releases/download/v${ZREGEX_VERSION}/libzregex-${target}.tar.gz"
  local tmp_tar="${ZREGEX_CACHE_ROOT}/libzregex-${target}.tar.gz"
  mkdir -p "${ZREGEX_CACHE_ROOT}"
  if curl -fsSL -o "${tmp_tar}" "${url}"; then
    rm -rf "${dest}"
    mkdir -p "${dest}"
    tar -xzf "${tmp_tar}" -C "${dest}"
    rm -f "${tmp_tar}"
    printf '%s' "${dest}"
    return 0
  fi
  return 1
}

# All 64-bit POSIX targets supported by Zig 0.17 std.Io.fiber + z-run
# (static musl on Linux so binaries and .a run on any distro regardless of glibc).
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

echo "=== Building z-run ${TAG} locally (${#TARGETS[@]} targets: CLI + libzrun.a + libzrun-core.a, ReleaseFast) ==="

BUILT_CLI=()
FAILED_CLI=()
BUILT_SDK=()
FAILED_SDK=()
BUILT_CORE=()
FAILED_CORE=()

for target in "${TARGETS[@]}"; do
  echo ""
  REGEX_EXTRA_ARGS=()
  if REGEX_DIR="$(resolve_zregex_sdk "${target}")"; then
    echo "--> [${target}] Using precompiled libzregex.a (${REGEX_DIR})"
    REGEX_EXTRA_ARGS=("-Dregex-sdk-dir=${REGEX_DIR}")
  else
    echo "--> [${target}] Precompiled libzregex.a not found; compiling z-regex from source"
  fi

  echo "--> [${target}] Building CLI binary..."
  CLI_PREFIX="${DIST_DIR}/stage-cli-${target}"
  if zig build install \
      -Dtarget="${target}" \
      -Doptimize=ReleaseFast \
      "${REGEX_EXTRA_ARGS[@]}" \
      --prefix "${CLI_PREFIX}"; then
    ARCHIVE="${DIST_DIR}/z-run-${target}.tar.gz"
    tar -czf "${ARCHIVE}" -C "${CLI_PREFIX}/bin" z-run
    SIZE="$(du -h "${ARCHIVE}" | awk '{print $1}')"
    echo "    OK: ${ARCHIVE} (${SIZE})"
    BUILT_CLI+=("${target}")
  else
    echo "    FAIL (CLI): ${target}"
    FAILED_CLI+=("${target}")
  fi
  rm -rf "${CLI_PREFIX}"

  echo "--> [${target}] Building full static SDK (libzrun.a + zrun_sdk.zig + zrun.h)..."
  SDK_PREFIX="${DIST_DIR}/stage-sdk-${target}"
  if zig build lib \
      -Dlinkage=static \
      -Dtarget="${target}" \
      -Doptimize=ReleaseFast \
      "${REGEX_EXTRA_ARGS[@]}" \
      --prefix "${SDK_PREFIX}"; then
    SDK_ARCHIVE="${DIST_DIR}/libzrun-${target}.tar.gz"
    tar -czf "${SDK_ARCHIVE}" -C "${SDK_PREFIX}" lib/libzrun.a sdk/zrun_sdk.zig include/zrun.h
    SDK_SIZE="$(du -h "${SDK_ARCHIVE}" | awk '{print $1}')"
    echo "    OK: ${SDK_ARCHIVE} (${SDK_SIZE})"
    BUILT_SDK+=("${target}")
  else
    echo "    FAIL (SDK): ${target}"
    FAILED_SDK+=("${target}")
  fi
  rm -rf "${SDK_PREFIX}"

  echo "--> [${target}] Building minimal core SDK (libzrun-core.a + zrun_sdk.zig + zrun.h)..."
  CORE_PREFIX="${DIST_DIR}/stage-core-${target}"
  if zig build lib-core \
      -Dlinkage=static \
      -Dtarget="${target}" \
      -Doptimize=ReleaseFast \
      "${REGEX_EXTRA_ARGS[@]}" \
      --prefix "${CORE_PREFIX}"; then
    CORE_ARCHIVE="${DIST_DIR}/libzrun-core-${target}.tar.gz"
    tar -czf "${CORE_ARCHIVE}" -C "${CORE_PREFIX}" lib/libzrun-core.a sdk/zrun_sdk.zig include/zrun.h
    CORE_SIZE="$(du -h "${CORE_ARCHIVE}" | awk '{print $1}')"
    echo "    OK: ${CORE_ARCHIVE} (${CORE_SIZE})"
    BUILT_CORE+=("${target}")
  else
    echo "    FAIL (CORE): ${target}"
    FAILED_CORE+=("${target}")
  fi
  rm -rf "${CORE_PREFIX}"
done

echo ""
echo "=== Generating SHA256SUMS.txt ==="
(
  cd "$DIST_DIR"
  sha256sum z-run-*.tar.gz libzrun-*.tar.gz > SHA256SUMS.txt
)
cat "${DIST_DIR}/SHA256SUMS.txt"

echo ""
echo "=== Summary ==="
echo "CLI Built  (${#BUILT_CLI[@]}): ${BUILT_CLI[*]}"
if [ "${#FAILED_CLI[@]}" -gt 0 ]; then
  echo "CLI Failed (${#FAILED_CLI[@]}): ${FAILED_CLI[*]}"
fi
echo "SDK Built  (${#BUILT_SDK[@]}): ${BUILT_SDK[*]}"
if [ "${#FAILED_SDK[@]}" -gt 0 ]; then
  echo "SDK Failed (${#FAILED_SDK[@]}): ${FAILED_SDK[*]}"
fi
echo "Core Built (${#BUILT_CORE[@]}): ${BUILT_CORE[*]}"
if [ "${#FAILED_CORE[@]}" -gt 0 ]; then
  echo "Core Failed (${#FAILED_CORE[@]}): ${FAILED_CORE[*]}"
fi

echo ""
echo "To publish to GitHub Releases (no CI build):"
echo "  gh release create ${TAG} ${DIST_DIR}/z-run-*.tar.gz ${DIST_DIR}/libzrun-*.tar.gz ${DIST_DIR}/SHA256SUMS.txt \\"
echo "    --title \"z-run ${TAG}\" --generate-notes"
