#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
QUICHE_DIR="${ROOT_DIR}/ThirdParty/quiche"
OUT_DIR="${ROOT_DIR}/build/quiche"
CARGO_TARGET_DIR="${OUT_DIR}/cargo-target"
PROFILE="${QUICHE_PROFILE:-release}"
FEATURES="${QUICHE_FEATURES:-ffi,pkg-config-meta,qlog}"
TARGET_DEVICE="aarch64-apple-ios"

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1"
    exit 1
  fi
}

require_command cargo
require_command rustup
require_command xcodebuild

if [[ ! -f "${QUICHE_DIR}/Cargo.toml" ]]; then
  echo "Missing quiche source at ${QUICHE_DIR}"
  echo "Run: git submodule update --init --recursive"
  exit 1
fi

if [[ ! -d "${QUICHE_DIR}/quiche/include" ]]; then
  echo "quiche headers not found at ${QUICHE_DIR}/quiche/include"
  exit 1
fi

mkdir -p "${OUT_DIR}/lib" "${CARGO_TARGET_DIR}"

echo "==> Building quiche for physical iOS devices only"
rustup target add "${TARGET_DEVICE}"

export CARGO_TARGET_DIR
export CMAKE_OSX_DEPLOYMENT_TARGET="${QUICHE_DEPLOYMENT_TARGET:-16.0}"
export IPHONEOS_DEPLOYMENT_TARGET="${QUICHE_DEPLOYMENT_TARGET:-16.0}"

cargo rustc \
  --manifest-path "${QUICHE_DIR}/Cargo.toml" \
  --package quiche \
  --profile "${PROFILE}" \
  --features "${FEATURES}" \
  --target "${TARGET_DEVICE}" \
  --crate-type staticlib

source_lib="${CARGO_TARGET_DIR}/${TARGET_DEVICE}/${PROFILE}/libquiche.a"
if [[ ! -f "${source_lib}" ]]; then
  echo "Expected artifact not found: ${source_lib}"
  exit 1
fi

device_dir="${OUT_DIR}/lib/${TARGET_DEVICE}"
mkdir -p "${device_dir}"
cp "${source_lib}" "${device_dir}/libquiche.a"

headers_dir="${OUT_DIR}/include"
rm -rf "${headers_dir}"
mkdir -p "${headers_dir}"
cp -R "${QUICHE_DIR}/quiche/include/." "${headers_dir}/"

xcframework_path="${OUT_DIR}/quiche.xcframework"
rm -rf "${xcframework_path}"
xcodebuild -create-xcframework \
  -library "${device_dir}/libquiche.a" -headers "${headers_dir}" \
  -output "${xcframework_path}"

echo
echo "Device-only quiche XCFramework generated: ${xcframework_path}"
