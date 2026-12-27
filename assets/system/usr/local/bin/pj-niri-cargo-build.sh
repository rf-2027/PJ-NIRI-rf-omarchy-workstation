#!/usr/bin/env bash
# ==============================================================================
# pj-niri-cargo-build.sh — Compilación reproducible de niri-edge con
#                          compatibilidad libdisplay-info >= 0.4.0
# ==============================================================================
# Arch Linux / Omarchy publica libdisplay-info 0.4.0, pero niri-edge (y su
# dependencia git smithay-drm-extras) fija libdisplay-info-sys 0.3.0, cuyo
# metadata system-deps exige `libdisplay-info < 0.4.0`. Sin este parche,
# `cargo build --release` aborta con:
#   Package dependency requirement 'libdisplay-info < 0.4.0' could not be satisfied.
#
# La solución aplica exactamente el mismo parche que el CI de
# StatIndet/niri-edge usa en su job de FreeBSD (.github/workflows/ci.yml):
# relajar el límite superior de system-deps en una copia local del crate
# `libdisplay-info-sys-0.3.0`, inyectada vía `cargo --config patch.crates-io`
# sin modificar el checkout del fork ni el registro de cargo del usuario.
#
# Solo se activa cuando pkg-config reporta libdisplay-info >= 0.4.0; en
# máquinas con 0.3.x el build es un `cargo build --release` estándar.
# ==============================================================================

set -euo pipefail

SRC_DIR="${SRC_DIR:-/opt/src/niri-edge}"
BUILD_USER="${BUILD_USER:-$(stat -c %U "$(dirname "$SRC_DIR")" 2>/dev/null || id -un)}"
BUILD_GROUP="$(id -gn "$BUILD_USER")"
BUILD_HOME="$(getent passwd "$BUILD_USER" | cut -d: -f6)"
CARGO_HOME_TOOL="${CARGO_HOME:-${BUILD_HOME}/.cargo}"
PATCHES_DIR="$(dirname "$SRC_DIR")/.cargo-patches"
PATCH_CRATE="libdisplay-info-sys"
PATCH_DIR_NAME="${PATCH_CRATE}-0.3.0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --src-dir)    SRC_DIR="$2"; shift 2 ;;
    --build-user) BUILD_USER="$2"; shift 2 ;;
    *) echo "Uso: $0 [--src-dir DIR] [--build-user USER]" >&2; exit 2 ;;
  esac
done

if [[ ! -d "${SRC_DIR}/.git" ]]; then
  echo "[ERROR] No se encontró el checkout de niri-edge en ${SRC_DIR}" >&2
  exit 1
fi

run_as_builder() {
  if [[ "$(id -un)" == "$BUILD_USER" ]]; then
    env CARGO_HOME="$CARGO_HOME_TOOL" CARGO_NET_GIT_FETCH_WITH_CLI=true "$@"
  else
    sudo -u "$BUILD_USER" -H env \
      CARGO_HOME="$CARGO_HOME_TOOL" CARGO_NET_GIT_FETCH_WITH_CLI=true "$@"
  fi
}

# Asegura que las fuentes de libdisplay-info-sys-0.3.0 estén en el registro local.
run_as_builder cargo fetch --manifest-path "${SRC_DIR}/Cargo.toml"

CARGO_CONFIG_ARGS=()
LDI_VERSION="$(pkg-config --modversion libdisplay-info 2>/dev/null || true)"
if [[ -n "$LDI_VERSION" ]] && (( $(vercmp "$LDI_VERSION" "0.4.0") >= 0 )); then
  REGISTRY_SRC="$(find "${CARGO_HOME_TOOL}/registry/src" -maxdepth 2 \
    -type d -name "$PATCH_DIR_NAME" 2>/dev/null | head -1 || true)"
  if [[ -z "$REGISTRY_SRC" ]]; then
    echo "[ERROR] No se encontró ${PATCH_DIR_NAME} en ${CARGO_HOME_TOOL}/registry/src" >&2
    exit 1
  fi

  PATCH_DIR="${PATCHES_DIR}/${PATCH_DIR_NAME}"
  install -d -o "$BUILD_USER" -g "$BUILD_GROUP" -m 2770 "$PATCHES_DIR"
  rm -rf "$PATCH_DIR"
  cp -a "$REGISTRY_SRC" "$PATCH_DIR"
  chmod -R u+w "$PATCH_DIR"
  chown -R "${BUILD_USER}:${BUILD_GROUP}" "$PATCH_DIR"
  sed -i 's/^version = ">= 0.1.0, < 0.4.0"$/version = ">= 0.1.0"/' "${PATCH_DIR}/Cargo.toml"

  echo "[INFO] libdisplay-info ${LDI_VERSION} detectado: aplicando parche de compatibilidad a ${PATCH_DIR_NAME}."
  CARGO_CONFIG_ARGS+=(--config "patch.crates-io.${PATCH_CRATE}.path=\"${PATCH_DIR}\"")
fi

# Cargo reescribe Cargo.lock al resolver el [patch]; se restaura si el checkout
# estaba limpio para no ensuciar el fork (forkhub / git merge --ff-only).
LOCK_WAS_CLEAN=true
if ! git -C "$SRC_DIR" diff --quiet -- Cargo.lock; then
  LOCK_WAS_CLEAN=false
fi

(
  cd "$SRC_DIR"
  run_as_builder cargo "${CARGO_CONFIG_ARGS[@]}" build --release
)

if [[ "$LOCK_WAS_CLEAN" == true ]] && ! git -C "$SRC_DIR" diff --quiet -- Cargo.lock; then
  git -C "$SRC_DIR" checkout -- Cargo.lock
fi
