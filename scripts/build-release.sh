#!/usr/bin/env bash
set -euo pipefail

# Single-pass modular release builder for z-run.
#
# 1. Copies/downloads the single unified all-targets archive from each library
#    repo (libzregex, libzyaml, libztoml, libzvoca, libzargs, libzcrypto).
# 2. Compiles z-interpreter ONCE per target into `libzrun-core.a` (7 POSIX
#    targets) and `libzrun-core.so` (3 Linux GNU targets) + `libzregex-stub`.
# 3. Links the `z-run` CLI binary in ~3s per target against `libzrun-core` +
#    `libzregex` + all 5 plugins (both static `.a` and Linux dynamic `.so`).
# 4. Packages ONE unified all-in-one SDK archive `zrun-sdk-v<VERSION>.tar.gz`
#    containing ALL 7 `.a` targets + ALL 3 Linux `.so` targets (`lib/<target>/`)
#    for instant native AND cross-compilation builds!
#
# Usage:
#   cd ~/z-run && bash scripts/build-release.sh

VERSION="$(grep 'pub const version' src/version.zig | sed -E 's/.*"([^"]+)".*/\1/')"
TAG="v${VERSION}"
DIST_DIR="dist/${TAG}"

ZREGEX_VERSION="${ZREGEX_VERSION:-1.0.1}"

PLUGIN_SPECS=(
  "z-regex:v${ZREGEX_VERSION}:libzregex"
  "z-json:v1.0.1:libzjson"
  "z-yaml:v1.0.1:libzyaml"
  "z-toml:v1.0.1:libztoml"
  "z-voca:v0.4.0:libzvoca"
  "z-args:v0.4.0:libzargs"
  "z-crypto:v0.3.0:libzcrypto"
  "z-libqr:v1.7.0:libzqr"
  "z-fetch:v0.1.0:libzfetch"
  "z-html:v0.1.2:libzhtml"
  "z-css:v1.0.1:libzcss"
  "z-dom:v1.0.0:libzdom"
  "z-kdl:v0.1.3:libzkdl"
  "z-md:v1.0.1:libzmd"
  "z-xml:v0.1.3:libzxml"
  "z-shell:v0.1.1:libzshell"
)

TARGETS=(
  "x86_64-linux-musl"
  "aarch64-linux-musl"
  "riscv64-linux-musl"
  "aarch64-macos"
  "x86_64-macos"
  "x86_64-freebsd"
  "aarch64-freebsd"
  "x86_64-windows-gnu"
  "aarch64-windows-gnu"
)

DYNAMIC_TARGETS=(
  "x86_64-linux-gnu"
  "aarch64-linux-gnu"
  "riscv64-linux-gnu"
)

fetch_unified_lib() {
  local repo_dir="$1"
  local tag="$2"
  local libbase="$3"
  local dest="$4"
  local archive="${libbase}-${tag}.tar.gz"
  local local_path="../${repo_dir}/dist/${tag}/${archive}"
  if [ -f "${local_path}" ]; then
    echo "--> Copying ${local_path}..."
    tar -xzf "${local_path}" -C "${dest}"
    return 0
  fi
  local url="https://github.com/carlos-sweb/${repo_dir}/releases/download/${tag}/${archive}"
  local tmp_file="${dest}/.tmp-${archive}"
  echo "--> Downloading ${url}..."
  if curl -fsSL -o "${tmp_file}" "${url}"; then
    tar -xzf "${tmp_file}" -C "${dest}"
    rm -f "${tmp_file}"
    return 0
  fi
  echo "    ERROR: missing ${archive}" >&2
  return 1
}

CLI_ONLY=0
PLUGINS_ONLY=0
if [ "${1:-}" = "--cli-only" ]; then
  CLI_ONLY=1
elif [ "${1:-}" = "--plugins-only" ]; then
  PLUGINS_ONLY=1
fi

TOTAL_START=$SECONDS
fmt_dur() {
  local s="$1"
  printf '%dm%02ds' $((s / 60)) $((s % 60))
}

SDK_STAGE="${DIST_DIR}/stage-zrun-sdk"
rm -rf "${SDK_STAGE}"
mkdir -p "${SDK_STAGE}/lib" "${SDK_STAGE}/sdk" "${SDK_STAGE}/include"

if [ "${CLI_ONLY}" = "1" ] && [ -f "${DIST_DIR}/zrun-sdk-${TAG}.tar.gz" ]; then
  echo "=== --cli-only: Reusing existing ${DIST_DIR}/zrun-sdk-${TAG}.tar.gz (0 core recompiles!) ==="
  tar -xzf "${DIST_DIR}/zrun-sdk-${TAG}.tar.gz" -C "${SDK_STAGE}"
elif [ "${PLUGINS_ONLY}" = "1" ] && [ -f "${DIST_DIR}/zrun-sdk-${TAG}.tar.gz" ]; then
  echo "=== --plugins-only: Reusing libzrun-core from ${DIST_DIR}/zrun-sdk-${TAG}.tar.gz + refreshing plugins ==="
  tar -xzf "${DIST_DIR}/zrun-sdk-${TAG}.tar.gz" -C "${SDK_STAGE}"
  for spec in "${PLUGIN_SPECS[@]}"; do
    IFS=':' read -r repo tag libbase <<< "${spec}"
    fetch_unified_lib "${repo}" "${tag}" "${libbase}" "${SDK_STAGE}"
  done
else
  CLI_ONLY=0
  PLUGINS_ONLY=0
  rm -rf "$DIST_DIR"
  mkdir -p "$DIST_DIR"
  mkdir -p "${SDK_STAGE}/lib" "${SDK_STAGE}/sdk" "${SDK_STAGE}/include"

  echo "=== Step 1: Collecting all precompiled unified libraries (.a + .so, all targets) ==="
  t0=$SECONDS
  for spec in "${PLUGIN_SPECS[@]}"; do
    IFS=':' read -r repo tag libbase <<< "${spec}"
    fetch_unified_lib "${repo}" "${tag}" "${libbase}" "${SDK_STAGE}"
  done
  echo "    Step 1 done in $(fmt_dur $((SECONDS - t0)))"
fi

# Prepare per-target zregex SDK prefix expected by `-Dregex-sdk-dir`
REGEX_PREFIX="${DIST_DIR}/stage-regex-prefix"
rm -rf "${REGEX_PREFIX}"
mkdir -p "${REGEX_PREFIX}/sdk" "${REGEX_PREFIX}/lib"
cp -a "${SDK_STAGE}/sdk/zregex_sdk.zig" "${REGEX_PREFIX}/sdk/"

BUILT_CLI=()
FAILED_CLI=()
BUILT_CORE=()
FAILED_CORE=()
BUILT_DYN=()
FAILED_DYN=()

echo ""
echo "=== Step 2: Building libzrun-core (9 static targets incl. Windows) + linking modular z-run CLI ==="
for target in "${TARGETS[@]}"; do
  echo ""
  is_win=0
  [[ "${target}" == *windows* ]] && is_win=1
  if [ "${is_win}" = "1" ]; then
    cp -f "${SDK_STAGE}/lib/${target}/zregex.lib" "${REGEX_PREFIX}/lib/libzregex.a"
  else
    cp -f "${SDK_STAGE}/lib/${target}/libzregex.a" "${REGEX_PREFIX}/lib/libzregex.a"
  fi

  CORE_PREFIX="${DIST_DIR}/stage-core-${target}"
  CLI_PREFIX="${DIST_DIR}/stage-cli-${target}"
  rm -rf "${CORE_PREFIX}" "${CLI_PREFIX}"

  if [ "${CLI_ONLY}" = "1" ]; then
    BUILT_CORE+=("${target}")
    core_ok=1
  elif [ "${PLUGINS_ONLY}" = "1" ]; then
    echo "--> [${target}] Building qr + fetch plugins (reusing core)..."
    t0=$SECONDS
    if zig build lib-voca lib-args lib-crypto lib-qr lib-fetch lib-dom lib-kdl lib-md lib-xml lib-shell \
        -Dlinkage=static \
        -Dtarget="${target}" \
        -Doptimize=ReleaseFast \
        -Dregex-sdk-dir="$(pwd)/${REGEX_PREFIX}" \
        --prefix "${CORE_PREFIX}"; then
      echo "    OK plugins ($(fmt_dur $((SECONDS - t0))))"
      mkdir -p "${SDK_STAGE}/lib/${target}"
      cp -a "${CORE_PREFIX}/lib/"*zvoca_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zargs_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zcrypto_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zqr_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zfetch_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zdom_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zkdl_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zmd_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zxml_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zshell_plugin* "${SDK_STAGE}/lib/${target}/"
      BUILT_CORE+=("${target}")
      core_ok=1
    else
      core_ok=0
    fi
  else
    echo "--> [${target}] Building core + regex-stub + qr/fetch plugins..."
    t0=$SECONDS
    if zig build lib-core \
        -Dlinkage=static \
        -Dtarget="${target}" \
        -Doptimize=ReleaseFast \
        -Dregex-sdk-dir="$(pwd)/${REGEX_PREFIX}" \
        --prefix "${CORE_PREFIX}"; then
      echo "    OK core ($(fmt_dur $((SECONDS - t0))))"
      mkdir -p "${SDK_STAGE}/lib/${target}"
      cp -a "${CORE_PREFIX}/lib/"*zrun-core* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zregex-stub* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zvoca_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zargs_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zcrypto_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zqr_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zfetch_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zdom_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zkdl_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zmd_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zxml_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zshell_plugin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*ztemporal_builtin* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*ztemporal_stub* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zjson_stub* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*zyaml_stub* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/lib/"*ztoml_stub* "${SDK_STAGE}/lib/${target}/"
      cp -a "${CORE_PREFIX}/sdk/zrun_sdk.zig" "${SDK_STAGE}/sdk/"
      cp -a "${CORE_PREFIX}/include/zrun.h" "${SDK_STAGE}/include/"
      BUILT_CORE+=("${target}")
      core_ok=1
    else
      core_ok=0
    fi
  fi

  if [ "${core_ok}" = "1" ]; then

    echo "--> [${target}] Linking modular z-run CLI..."
    t1=$SECONDS
    if zig build install \
        -Dtarget="${target}" \
        -Doptimize=ReleaseFast \
        -Dlinkage=static \
        -Dcore-lib-dir="$(pwd)/${SDK_STAGE}/lib/${target}" \
        -Dplugins-dir="$(pwd)/${SDK_STAGE}/lib/${target}" \
        --prefix "${CLI_PREFIX}"; then
      ARCHIVE="${DIST_DIR}/z-run-${target}.tar.gz"
      if [ "${is_win}" = "1" ]; then
        tar -czf "${ARCHIVE}" -C "${CLI_PREFIX}/bin" z-run.exe
      else
        tar -czf "${ARCHIVE}" -C "${CLI_PREFIX}/bin" z-run
      fi
      echo "    OK: ${ARCHIVE} ($(du -h "${ARCHIVE}" | awk '{print $1}'), $(fmt_dur $((SECONDS - t1))))"
      BUILT_CLI+=("${target}")
    else
      echo "    FAIL (CLI link): ${target}"
      FAILED_CLI+=("${target}")
    fi
  else
    echo "    FAIL (CORE): ${target}"
    FAILED_CORE+=("${target}")
    FAILED_CLI+=("${target}")
  fi

  rm -rf "${CORE_PREFIX}" "${CLI_PREFIX}"
done

echo ""
echo "=== Step 3: Building libzrun-core.so (3 Linux GNU targets) + linking dynamic z-run CLI ==="
for target in "${DYNAMIC_TARGETS[@]}"; do
  echo ""
  musl_target="${target/-linux-gnu/-linux-musl}"
  cp -f "${SDK_STAGE}/lib/${musl_target}/libzregex.a" "${REGEX_PREFIX}/lib/libzregex.a"

  DYN_CORE_PREFIX="${DIST_DIR}/stage-dyn-core-${target}"
  DYN_CLI_PREFIX="${DIST_DIR}/stage-dyn-cli-${target}"
  rm -rf "${DYN_CORE_PREFIX}" "${DYN_CLI_PREFIX}"

  if [ "${CLI_ONLY}" = "1" ]; then
    BUILT_DYN+=("core:${target}")
    dyn_core_ok=1
  elif [ "${PLUGINS_ONLY}" = "1" ]; then
    echo "--> [${target}] Building qr + fetch .so plugins (reusing core.so)..."
    t0=$SECONDS
    if zig build lib-voca lib-args lib-crypto lib-qr lib-fetch lib-dom lib-kdl lib-md lib-xml lib-shell \
        -Dlinkage=dynamic \
        -Dtarget="${target}" \
        -Doptimize=ReleaseFast \
        -Dregex-sdk-dir="$(pwd)/${REGEX_PREFIX}" \
        --prefix "${DYN_CORE_PREFIX}"; then
      echo "    OK plugins.so ($(fmt_dur $((SECONDS - t0))))"
      mkdir -p "${SDK_STAGE}/lib/${target}"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzvoca_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzargs_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzcrypto_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzqr_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzfetch_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzdom_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzkdl_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzmd_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzxml_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzshell_plugin.so* "${SDK_STAGE}/lib/${target}/"
      BUILT_DYN+=("core:${target}")
      dyn_core_ok=1
    else
      dyn_core_ok=0
    fi
  else
    echo "--> [${target}] Building libzrun-core.so + libzregex-stub.so..."
    t0=$SECONDS
    if zig build lib-core \
        -Dlinkage=dynamic \
        -Dtarget="${target}" \
        -Doptimize=ReleaseFast \
        -Dregex-sdk-dir="$(pwd)/${REGEX_PREFIX}" \
        --prefix "${DYN_CORE_PREFIX}"; then
      echo "    OK core.so ($(fmt_dur $((SECONDS - t0))))"
      mkdir -p "${SDK_STAGE}/lib/${target}"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzrun-core.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzregex-stub.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzvoca_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzargs_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzcrypto_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzqr_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzfetch_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzdom_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzkdl_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzmd_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzxml_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzshell_plugin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libztemporal_builtin.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libztemporal_stub.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzjson_stub.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libzyaml_stub.so* "${SDK_STAGE}/lib/${target}/"
      cp -a "${DYN_CORE_PREFIX}/lib"/libztoml_stub.so* "${SDK_STAGE}/lib/${target}/"
      BUILT_DYN+=("core:${target}")
      dyn_core_ok=1
    else
      dyn_core_ok=0
    fi
  fi

  if [ "${dyn_core_ok}" = "1" ]; then

    echo "--> [${target}] Linking dynamic z-run CLI..."
    t1=$SECONDS
    if zig build install \
        -Dtarget="${target}" \
        -Doptimize=ReleaseFast \
        -Dlinkage=dynamic \
        -Dcore-lib-dir="$(pwd)/${SDK_STAGE}/lib/${target}" \
        -Dplugins-dir="$(pwd)/${SDK_STAGE}/lib/${target}" \
        --prefix "${DYN_CLI_PREFIX}"; then
      mkdir -p "${DYN_CLI_PREFIX}/lib"
      cp -a "${SDK_STAGE}/lib/${target}"/libz*.so* "${DYN_CLI_PREFIX}/lib/"
      DYN_CLI_ARCHIVE="${DIST_DIR}/z-run-${target}-shared.tar.gz"
      tar -czf "${DYN_CLI_ARCHIVE}" -C "${DYN_CLI_PREFIX}" bin/z-run lib
      echo "    OK: ${DYN_CLI_ARCHIVE} ($(du -h "${DYN_CLI_ARCHIVE}" | awk '{print $1}'), $(fmt_dur $((SECONDS - t1))))"
      BUILT_DYN+=("cli:${target}")
    else
      echo "    FAIL (DYN CLI link): ${target}"
      FAILED_DYN+=("cli:${target}")
    fi
  else
    echo "    FAIL (DYN CORE): ${target}"
    FAILED_DYN+=("core:${target}")
  fi

  rm -rf "${DYN_CORE_PREFIX}" "${DYN_CLI_PREFIX}"
done

rm -rf "${REGEX_PREFIX}"

UNIFIED_SDK="${DIST_DIR}/zrun-sdk-${TAG}.tar.gz"
if [ "${CLI_ONLY}" = "0" ]; then
  echo ""
  echo "=== Step 4: Packaging ONE unified all-in-one SDK archive (all 7 .a + 3 .so targets) ==="
  tar -czf "${UNIFIED_SDK}" -C "${SDK_STAGE}" sdk include lib
  echo "    OK: ${UNIFIED_SDK} ($(du -h "${UNIFIED_SDK}" | awk '{print $1}'))"
fi
rm -rf "${SDK_STAGE}"

echo ""
echo "=== Generating SHA256SUMS.txt ==="
(
  cd "$DIST_DIR"
  sha256sum z-run-*.tar.gz "zrun-sdk-${TAG}.tar.gz" > SHA256SUMS.txt
)
cat "${DIST_DIR}/SHA256SUMS.txt"

echo ""
echo "=== Summary ==="
echo "Core .a Built (${#BUILT_CORE[@]}): ${BUILT_CORE[*]:-none}"
echo "CLI  .a Built (${#BUILT_CLI[@]}): ${BUILT_CLI[*]:-none}"
echo "Dyn .so Built (${#BUILT_DYN[@]}): ${BUILT_DYN[*]:-none}"
echo "Unified SDK: ${UNIFIED_SDK}"
echo "Total elapsed: $(fmt_dur $((SECONDS - TOTAL_START)))"
if [ ${#FAILED_CLI[@]} -gt 0 ] || [ ${#FAILED_CORE[@]} -gt 0 ] || [ ${#FAILED_DYN[@]} -gt 0 ]; then
  echo "Failed CLI: ${FAILED_CLI[*]:-none} | Core: ${FAILED_CORE[*]:-none} | Dyn: ${FAILED_DYN[*]:-none}"
  exit 1
fi
