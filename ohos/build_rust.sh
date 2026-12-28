#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RUST_CRATE="${REPO_ROOT}/packages/localsend_ohos"
LIBS_DIR="${SCRIPT_DIR}/entry/libs"

MODE="${1:-release}"

if ! command -v ohrs >/dev/null 2>&1; then
  echo "Error: 'ohrs' is not installed."
  echo "Install it via: cargo install ohrs"
  exit 1
fi

if [[ -z "${OHOS_NDK_HOME:-}" ]]; then
  # Auto-detect default DevEco Studio OpenHarmony SDK path on macOS
  # Note: ohrs expects the parent directory containing `native/`
  DEFAULT_NDK="/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony"
  if [[ -d "${DEFAULT_NDK}/native" ]]; then
    export OHOS_NDK_HOME="${DEFAULT_NDK}"
    echo "Auto-detected OHOS_NDK_HOME=${OHOS_NDK_HOME}"
  else
    echo "Error: OHOS_NDK_HOME is not set."
    echo "Example: export OHOS_NDK_HOME=\"/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony\""
    exit 1
  fi
else
  # Strip trailing /native if present, since ohrs appends /native itself
  OHOS_NDK_HOME="${OHOS_NDK_HOME%/}"
  if [[ "${OHOS_NDK_HOME}" == */native ]]; then
    export OHOS_NDK_HOME="${OHOS_NDK_HOME%/native}"
    echo "Normalized OHOS_NDK_HOME=${OHOS_NDK_HOME}"
  fi
fi

echo "==> Ensuring HarmonyOS Rust targets are installed for active toolchain..."
cd "${RUST_CRATE}"
rustup target add aarch64-unknown-linux-ohos x86_64-unknown-linux-ohos armv7-unknown-linux-ohos

echo "==> Building localsend_ohos (${MODE}) with ohrs..."
if [[ "${MODE}" == "release" ]]; then
  ohrs build --release
else
  ohrs build
fi

mkdir -p "${LIBS_DIR}/arm64-v8a" "${LIBS_DIR}/x86_64"

COPIED=0
if [[ -f "${RUST_CRATE}/dist/arm64-v8a/liblocalsend_ohos.so" ]]; then
  cp "${RUST_CRATE}/dist/arm64-v8a/liblocalsend_ohos.so" "${LIBS_DIR}/arm64-v8a/"
  echo "Copied arm64-v8a/liblocalsend_ohos.so"
  COPIED=1
fi

if [[ -f "${RUST_CRATE}/dist/x86_64/liblocalsend_ohos.so" ]]; then
  cp "${RUST_CRATE}/dist/x86_64/liblocalsend_ohos.so" "${LIBS_DIR}/x86_64/"
  echo "Copied x86_64/liblocalsend_ohos.so"
  COPIED=1
fi

if [[ "${COPIED}" -eq 0 ]]; then
  echo "Error: No liblocalsend_ohos.so was produced in ${RUST_CRATE}/dist/."
  exit 1
fi

echo "==> Done! Now open '${SCRIPT_DIR}' in DevEco Studio and run on your HarmonyOS device/emulator."
