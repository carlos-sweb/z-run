#!/usr/bin/env bash
set -euo pipefail

# z-run official installer
# Usage:
#   curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash
#   ZRUN_VERSION=v0.1.32 curl -fsSL https://carlos-sweb.github.io/z-run/install.sh | bash

REPO="carlos-sweb/z-run"
INSTALL_DIR="${ZRUN_INSTALL_DIR:-$HOME/.z-run}"
BIN_DIR="$INSTALL_DIR/bin"
VERSION="${ZRUN_VERSION:-latest}"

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
  command -v "$1" >/dev/null 2>&1 || err "Se requiere '$1' para instalar z-run."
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
        *) err "Arquitectura Linux no soportada: $arch" ;;
      esac
      ;;
    Darwin)
      case "$arch" in
        arm64|aarch64) echo "aarch64-macos" ;;
        x86_64)        echo "x86_64-macos" ;;
        *) err "Arquitectura macOS no soportada: $arch" ;;
      esac
      ;;
    FreeBSD)
      case "$arch" in
        amd64|x86_64)  echo "x86_64-freebsd" ;;
        arm64|aarch64) echo "aarch64-freebsd" ;;
        *) err "Arquitectura FreeBSD no soportada: $arch" ;;
      esac
      ;;
    *)
      err "Sistema operativo no soportado: $os (z-run soporta Linux, macOS y FreeBSD)."
      ;;
  esac
}

TARGET="$(detect_target)"

if [ "$VERSION" = "latest" ]; then
  BASE_URL="https://github.com/$REPO/releases/latest/download"
else
  BASE_URL="https://github.com/$REPO/releases/download/$VERSION"
fi

ARCHIVE="z-run-${TARGET}.tar.gz"
DOWNLOAD_URL="${BASE_URL}/${ARCHIVE}"
SUMS_URL="${BASE_URL}/SHA256SUMS.txt"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

info "Instalando z-run (${TARGET})..."
printf "${DIM}  Descargando %s${RESET}\n" "$DOWNLOAD_URL"

curl -fsSL --retry 3 "$DOWNLOAD_URL" -o "$TMP_DIR/$ARCHIVE" \
  || err "No se pudo descargar $DOWNLOAD_URL (verifica que exista el release para $TARGET)."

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
        err "SHA256 inválido para $ARCHIVE (esperado $EXPECTED, obtenido $ACTUAL)"
      fi
      ok "SHA256 verificado"
    fi
  fi
fi

mkdir -p "$BIN_DIR"
tar -xzf "$TMP_DIR/$ARCHIVE" -C "$TMP_DIR"

if [ -f "$TMP_DIR/z-run" ]; then
  mv "$TMP_DIR/z-run" "$BIN_DIR/z-run"
else
  FOUND="$(find "$TMP_DIR" -maxdepth 2 -type f -name 'z-run' | head -n 1 || true)"
  [ -n "$FOUND" ] || err "Binario 'z-run' no encontrado dentro de $ARCHIVE."
  mv "$FOUND" "$BIN_DIR/z-run"
fi

chmod +x "$BIN_DIR/z-run"
ok "Instalado en $BIN_DIR/z-run"

# Add to PATH in user shell rc if not already present
add_to_path() {
  local rc_file="$1"
  local line='export PATH="$HOME/.z-run/bin:$PATH"'
  if [ -f "$rc_file" ] && grep -Fq "$BIN_DIR" "$rc_file" 2>/dev/null || grep -Fq '.z-run/bin' "$rc_file" 2>/dev/null; then
    return 0
  fi
  printf '\n# z-run\n%s\n' "$line" >> "$rc_file"
  ok "PATH actualizado en $rc_file"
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
        ok "PATH actualizado en ~/.config/fish/conf.d/z-run.fish"
        ;;
      *)    add_to_path "$HOME/.profile" ;;
    esac
    ;;
esac

INSTALLED_VER="$("$BIN_DIR/z-run" -v 2>/dev/null || echo "z-run")"
printf "\n${GREEN}${BOLD}%s listo para usar.${RESET}\n" "$INSTALLED_VER"
printf "Reinicia tu terminal o ejecuta:\n\n"
printf "  ${AMBER}export PATH=\"\$HOME/.z-run/bin:\$PATH\"${RESET}\n"
printf "  ${AMBER}z-run -e 'console.log(\"Hola desde z-run\", 42)'${RESET}\n\n"
