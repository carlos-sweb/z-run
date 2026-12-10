#!/usr/bin/env bash
set -euo pipefail

# z-run official installer
# Usage:
#   curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash
#   ZRUN_VERSION=v0.1.32 curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash
#   ZRUN_FORCE=1 curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash

REPO="carlos-sweb/z-run"
INSTALL_DIR="${ZRUN_INSTALL_DIR:-$HOME/.z-run}"
BIN_DIR="$INSTALL_DIR/bin"
VERSION="${ZRUN_VERSION:-latest}"
FORCE="${ZRUN_FORCE:-0}"

BOLD='\033[1m'
AMBER='\033[33m'
GREEN='\033[32m'
RED='\033[31m'
DIM='\033[90m'
RESET='\033[0m'

info()  { printf "${AMBER}==>${RESET} ${BOLD}%s${RESET}\n" "$*"; }
ok()    { printf "${GREEN}✓${RESET} %s\n" "$*"; }
err()   { printf "${RED}error:${RESET} %s\n" "$*" >&2; exit 1; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || err "'$1' is required to install z-run."
}

need_cmd curl
need_cmd tar

detect_target() {
  local os arch
  os="$(uname -s)"
  arch="$(uname -m)"

  case "$os" in
    Linux)
      case "$arch" in
        x86_64|amd64)       echo "x86_64-linux-musl" ;;
        aarch64|arm64)      echo "aarch64-linux-musl" ;;
        riscv64)            echo "riscv64-linux-musl" ;;
        *) err "Unsupported Linux architecture: $arch" ;;
      esac
      ;;
    Darwin)
      case "$arch" in
        arm64|aarch64) echo "aarch64-macos" ;;
        x86_64)        echo "x86_64-macos" ;;
        *) err "Unsupported macOS architecture: $arch" ;;
      esac
      ;;
    FreeBSD)
      case "$arch" in
        amd64|x86_64)  echo "x86_64-freebsd" ;;
        arm64|aarch64) echo "aarch64-freebsd" ;;
        *) err "Unsupported FreeBSD architecture: $arch" ;;
      esac
      ;;
    *)
      err "Unsupported OS: $os (z-run supports Linux, macOS, and FreeBSD)."
      ;;
  esac
}

resolve_latest_tag() {
  local final_url
  final_url="$(curl -fsSLI -H 'Cache-Control: no-cache' -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest" 2>/dev/null || true)"
  case "$final_url" in
    */releases/tag/*) printf '%s' "${final_url##*/releases/tag/}" ;;
    *) printf '' ;;
  esac
}

TARGET="$(detect_target)"

RESOLVED_TAG=""
if [ "$VERSION" = "latest" ]; then
  RESOLVED_TAG="$(resolve_latest_tag)"
  if [ -n "$RESOLVED_TAG" ]; then
    BASE_URL="https://github.com/$REPO/releases/download/$RESOLVED_TAG"
  else
    BASE_URL="https://github.com/$REPO/releases/latest/download"
  fi
else
  RESOLVED_TAG="$VERSION"
  BASE_URL="https://github.com/$REPO/releases/download/$VERSION"
fi

# Check if z-run is already installed at the target version
EXISTING_BIN=""
if [ -x "$BIN_DIR/z-run" ]; then
  EXISTING_BIN="$BIN_DIR/z-run"
elif command -v z-run >/dev/null 2>&1; then
  EXISTING_BIN="$(command -v z-run)"
fi

EXISTING_VER=""
if [ -n "$EXISTING_BIN" ]; then
  EXISTING_VER="$("$EXISTING_BIN" -v 2>/dev/null | awk '{print $2}' || true)"
fi

TARGET_VER="${RESOLVED_TAG#v}"
if [ "$FORCE" != "1" ] && [ -n "$EXISTING_VER" ] && [ -n "$TARGET_VER" ] && [ "$EXISTING_VER" = "$TARGET_VER" ]; then
  if [ "$VERSION" = "latest" ]; then
    ok "z-run ${EXISTING_VER} is already installed at ${EXISTING_BIN} (latest version)."
  else
    ok "z-run ${EXISTING_VER} is already installed at ${EXISTING_BIN}."
  fi
  printf "${DIM}  Set ZRUN_FORCE=1 to reinstall.${RESET}\n"
  exit 0
fi

ARCHIVE="z-run-${TARGET}.tar.gz"
DOWNLOAD_URL="${BASE_URL}/${ARCHIVE}"
SUMS_URL="${BASE_URL}/SHA256SUMS.txt"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ -n "$EXISTING_VER" ] && [ -n "$TARGET_VER" ]; then
  info "Upgrading z-run ${EXISTING_VER} -> ${TARGET_VER} (${TARGET})..."
elif [ -n "$TARGET_VER" ]; then
  info "Installing z-run ${TARGET_VER} (${TARGET})..."
else
  info "Installing z-run (${TARGET})..."
fi
printf "${DIM}  Downloading %s${RESET}\n" "$DOWNLOAD_URL"

curl -fsSL --retry 3 "$DOWNLOAD_URL" -o "$TMP_DIR/$ARCHIVE" \
  || err "Failed to download $DOWNLOAD_URL (check that a release exists for $TARGET)."

# Verify SHA256 if checksums and tool are available
if curl -fsSL "$SUMS_URL" -o "$TMP_DIR/SHA256SUMS.txt" 2>/dev/null; then
  EXPECTED="$(grep "  ${ARCHIVE}\$" "$TMP_DIR/SHA256SUMS.txt" | awk '{print $1}' || true)"
  if [ -n "$EXPECTED" ]; then
    ACTUAL=""
    if command -v sha256sum >/dev/null 2>&1; then
      ACTUAL="$(sha256sum "$TMP_DIR/$ARCHIVE" | awk '{print $1}')"
    elif command -v shasum >/dev/null 2>&1; then
      ACTUAL="$(shasum -a 256 "$TMP_DIR/$ARCHIVE" | awk '{print $1}')"
    fi
    if [ -n "$ACTUAL" ]; then
      if [ "$ACTUAL" != "$EXPECTED" ]; then
        err "SHA256 mismatch for $ARCHIVE (expected $EXPECTED, got $ACTUAL)"
      fi
      ok "SHA256 verified"
    fi
  fi
fi

mkdir -p "$BIN_DIR"
tar -xzf "$TMP_DIR/$ARCHIVE" -C "$TMP_DIR"

if [ -f "$TMP_DIR/z-run" ]; then
  mv "$TMP_DIR/z-run" "$BIN_DIR/z-run"
else
  FOUND="$(find "$TMP_DIR" -maxdepth 2 -type f -name 'z-run' | head -n 1 || true)"
  [ -n "$FOUND" ] || err "Binary 'z-run' not found inside $ARCHIVE."
  mv "$FOUND" "$BIN_DIR/z-run"
fi

chmod +x "$BIN_DIR/z-run"
ok "Installed to $BIN_DIR/z-run"

# Add to PATH in user shell rc if not already present
add_to_path() {
  local rc_file="$1"
  local line='export PATH="$HOME/.z-run/bin:$PATH"'
  if [ -f "$rc_file" ] && grep -Fq "$BIN_DIR" "$rc_file" 2>/dev/null || grep -Fq '.z-run/bin' "$rc_file" 2>/dev/null; then
    return 0
  fi
  printf '\n# z-run\n%s\n' "$line" >> "$rc_file"
  ok "Updated PATH in $rc_file"
}

case ":${PATH}:" in
  *":${BIN_DIR}:"*) ;;
  *)
    SHELL_NAME="$(basename "${SHELL:-sh}")"
    case "$SHELL_NAME" in
      zsh)  add_to_path "$HOME/.zshrc" ;;
      bash)
        if [ -f "$HOME/.bashrc" ]; then
          add_to_path "$HOME/.bashrc"
        else
          add_to_path "$HOME/.bash_profile"
        fi
        ;;
      fish)
        mkdir -p "$HOME/.config/fish/conf.d"
        echo 'fish_add_path "$HOME/.z-run/bin"' > "$HOME/.config/fish/conf.d/z-run.fish"
        ok "Updated PATH in ~/.config/fish/conf.d/z-run.fish"
        ;;
      *)    add_to_path "$HOME/.profile" ;;
    esac
    ;;
esac

INSTALLED_VER="$("$BIN_DIR/z-run" -v 2>/dev/null || echo "z-run")"
printf "\n${GREEN}${BOLD}%s is ready to use.${RESET}\n" "$INSTALLED_VER"
printf "Restart your terminal or run:\n\n"
printf "  ${AMBER}export PATH=\"\$HOME/.z-run/bin:\$PATH\"${RESET}\n"
printf "  ${AMBER}z-run -e 'console.log(\"Hello from z-run\", 42)'${RESET}\n\n"
