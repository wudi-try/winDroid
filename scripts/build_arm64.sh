#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build-arm64"
BUILD_ARG="${BUILD_DIR}"
TARGET="${1:-linux-gnu}"

to_unix_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -u "$1"
  else
    printf '%s\n' "$1"
  fi
}

win_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s\n' "$1"
  fi
}

find_android_sdk() {
  local candidate
  for candidate in \
    "${ANDROID_SDK_ROOT:-}" \
    "${ANDROID_HOME:-}" \
    "$(to_unix_path "${LOCALAPPDATA:-}/Android/Sdk" 2>/dev/null || true)" \
    "${HOME}/Android/Sdk" \
    "${HOME}/Library/Android/sdk"; do
    if [[ -n "${candidate}" && -d "${candidate}/ndk" ]]; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done
  return 1
}

case "${TARGET}" in
  native)
    cmake -S "${ROOT_DIR}" -B "${BUILD_DIR}" -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DWINDROID_STATIC=ON
    ;;
  linux-gnu)
    cmake -S "${ROOT_DIR}" -B "${BUILD_DIR}" -G Ninja \
      -DCMAKE_SYSTEM_NAME=Linux \
      -DCMAKE_SYSTEM_PROCESSOR=aarch64 \
      -DCMAKE_CXX_COMPILER=aarch64-linux-gnu-g++ \
      -DCMAKE_ASM_COMPILER=aarch64-linux-gnu-gcc \
      -DCMAKE_BUILD_TYPE=Release \
      -DWINDROID_STATIC=ON
    ;;
  android)
    SDK_DIR="$(find_android_sdk || true)"
    NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"
    if [[ -z "${NDK}" && -n "${SDK_DIR}" && -d "${SDK_DIR}/ndk" ]]; then
      NDK="$(ls -1d "${SDK_DIR}"/ndk/* 2>/dev/null | sort -V | tail -1)"
    fi
    if [[ -z "${NDK}" && -d /opt/android-ndk ]]; then
      NDK=/opt/android-ndk
    fi
    if [[ -z "${NDK}" || ! -f "${NDK}/build/cmake/android.toolchain.cmake" ]]; then
      echo "Android NDK not found; set ANDROID_NDK_HOME or ANDROID_SDK_ROOT." >&2
      exit 1
    fi

    CMAKE_BIN="${CMAKE_BIN:-$(command -v cmake || true)}"
    NINJA_BIN="${NINJA_BIN:-$(command -v ninja || true)}"
    if [[ -z "${CMAKE_BIN}" && -n "${SDK_DIR}" ]]; then
      CMAKE_BIN="$(ls -1 "${SDK_DIR}"/cmake/*/bin/cmake.exe "${SDK_DIR}"/cmake/*/bin/cmake 2>/dev/null | sort -V | tail -1 || true)"
    fi
    if [[ -z "${NINJA_BIN}" && -n "${SDK_DIR}" ]]; then
      NINJA_BIN="$(ls -1 "${SDK_DIR}"/cmake/*/bin/ninja.exe "${SDK_DIR}"/cmake/*/bin/ninja 2>/dev/null | sort -V | tail -1 || true)"
    fi
    if [[ -z "${CMAKE_BIN}" || -z "${NINJA_BIN}" ]]; then
      echo "cmake/ninja not found; set CMAKE_BIN and NINJA_BIN or install Android SDK CMake." >&2
      exit 1
    fi

    BUILD_DIR="${ROOT_DIR}/build-android"
    SRC_ARG="$(win_path "${ROOT_DIR}")"
    BUILD_ARG="$(win_path "${BUILD_DIR}")"
    TOOLCHAIN_ARG="$(win_path "${NDK}/build/cmake/android.toolchain.cmake")"
    NINJA_ARG="$(win_path "${NINJA_BIN}")"
    "${CMAKE_BIN}" -S "${SRC_ARG}" -B "${BUILD_ARG}" -G Ninja \
      -DCMAKE_TOOLCHAIN_FILE="${TOOLCHAIN_ARG}" \
      -DANDROID_ABI=arm64-v8a \
      -DANDROID_PLATFORM="${ANDROID_PLATFORM:-android-26}" \
      -DCMAKE_MAKE_PROGRAM="${NINJA_ARG}" \
      -DCMAKE_BUILD_TYPE=Release \
      -DWINDROID_STATIC=OFF
    cmake() { "${CMAKE_BIN}" "$@"; }
    ;;
  *)
    echo "Usage: $0 [linux-gnu|native|android]"
    exit 1
    ;;
esac

cmake --build "${BUILD_ARG}"
echo "[build] Output binary: ${BUILD_DIR}/ntkernel"
file "${BUILD_DIR}/ntkernel" || true
