#!/usr/bin/env bash
set -euo pipefail

# Keep MSYS from rewriting toolchain switches such as /nodefaultlib and /out:.
export MSYS_NO_PATHCONV=1

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DEVICE_DIR="/data/local/tmp/wd"
SERIAL=""

usage() {
  cat <<EOF
Usage: $0 [options]
  --device <serial>   Target adb serial (default: first online device)
  -h, --help          Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --device) SERIAL="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

host_path() {
  if [[ -n "${MSYSTEM:-}" ]] && command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s\n' "$1"
  fi
}

if [[ -d "${ROOT_DIR}/../tools/bin" ]]; then
  export PATH="${ROOT_DIR}/../tools/bin:${PATH}"
fi

find_tool() {
  local name="$1" candidate
  for candidate in "${name}" "${name}.exe"; do
    if command -v "${candidate}" >/dev/null 2>&1; then
      command -v "${candidate}"
      return 0
    fi
  done
  return 1
}

CLANG="$(find_tool clang || true)"
LLD_LINK="$(find_tool lld-link || true)"
LLVM_DLLTOOL="$(find_tool llvm-dlltool || true)"
if [[ -z "${CLANG}" || -z "${LLD_LINK}" ]]; then
  echo "[tests] clang and lld-link are required" >&2
  exit 1
fi

if ! command -v adb >/dev/null 2>&1; then
  for candidate in \
    "${ANDROID_SDK_ROOT:-}/platform-tools" \
    "${ANDROID_HOME:-}/platform-tools" \
    "${LOCALAPPDATA:-}/Android/Sdk/platform-tools" \
    "${HOME}/Android/Sdk/platform-tools"; do
    if [[ -n "${candidate}" && -x "${candidate}/adb" ]]; then
      export PATH="${candidate}:${PATH}"
      break
    fi
    if [[ -n "${candidate}" && -x "${candidate}/adb.exe" ]]; then
      export PATH="${candidate}:${PATH}"
      break
    fi
  done
fi
if ! command -v adb >/dev/null 2>&1; then
  echo "[tests] adb not found in PATH or Android SDK platform-tools" >&2
  exit 1
fi

if [[ -z "${SERIAL}" ]]; then
  SERIAL="$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')"
fi
if [[ -z "${SERIAL}" ]]; then
  echo "[tests] no online adb device found" >&2
  exit 1
fi
echo "[tests] device: ${SERIAL}"

adb_run() {
  if [[ -n "${MSYSTEM:-}" ]]; then
    MSYS_NO_PATHCONV=1 adb -s "${SERIAL}" "$@"
  else
    adb -s "${SERIAL}" "$@"
  fi
}

KERNEL="${ROOT_DIR}/build-android/ntkernel"
if [[ ! -f "${KERNEL}" ]]; then
  echo "[tests] missing ${KERNEL}; run scripts/build_arm64.sh android first" >&2
  exit 1
fi

WORK_DIR="${ROOT_DIR}/build-android/device-tests"
rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}"
WORK_HOST="$(host_path "${WORK_DIR}")"
ROOT_HOST="$(host_path "${ROOT_DIR}")"

build_raw_guest() {
  local name="$1" entry="$2" src="$3"
  "${CLANG}" --target=aarch64-windows-msvc -ffixed-x18 -ffreestanding \
    -fno-stack-protector -fno-builtin -mno-stack-arg-probe \
    -Wall -Wextra -Werror -O2 -c "${ROOT_HOST}/${src}" \
    -o "${WORK_HOST}/${name}.obj"
  "${LLD_LINK}" /subsystem:console /machine:arm64 "/entry:${entry}" \
    /nodefaultlib /fixed:no "${WORK_HOST}/${name}.obj" \
    "/out:${WORK_HOST}/${name}.exe"
}

build_lse_guest() {
  "${CLANG}" --target=aarch64-windows-msvc -march=armv8.3-a -ffreestanding \
    -fno-stack-protector -fno-builtin -mno-stack-arg-probe -O2 \
    -c "${ROOT_HOST}/tests/guest_lse_atomic/lse_atomic.c" \
    -o "${WORK_HOST}/lse_atomic.obj"
  "${LLD_LINK}" /subsystem:native /machine:arm64 /entry:NtProcessStartup \
    /nodefaultlib /fixed:no "${WORK_HOST}/lse_atomic.obj" \
    "/out:${WORK_HOST}/lse_atomic.exe"
}

build_gui_guest() {
  "${CLANG}" --target=aarch64-windows-msvc -ffreestanding -fno-stack-protector \
    -fno-builtin -mno-stack-arg-probe -O2 \
    -c "${ROOT_HOST}/tests/guest_win32k_gui/win32k_gui_test.c" \
    -o "${WORK_HOST}/win32k_gui_test.obj"
  "${LLD_LINK}" /subsystem:windows /machine:arm64 /entry:GuiTestEntry \
    /nodefaultlib /fixed:no "${WORK_HOST}/win32k_gui_test.obj" \
    "/out:${WORK_HOST}/win32k_gui_test.exe"
}

echo "[tests] building raw guests"
build_lse_guest
build_raw_guest abi_guest AbiGuestEntry tests/guest_win32k_abi/abi_guest.c
build_gui_guest
for guest in files procvm setproc sysinfo queries wnf; do
  build_raw_guest "${guest}" Entry "tests/guest_service_syscalls/${guest}.c"
done

adb_run shell "mkdir -p ${DEVICE_DIR}/devtests ${DEVICE_DIR}/devtestassets/Windows/System32"
adb_run push "$(host_path "${KERNEL}")" "${DEVICE_DIR}/ntkernel" >/dev/null
for guest in lse_atomic abi_guest win32k_gui_test files procvm setproc sysinfo queries wnf; do
  adb_run push "${WORK_HOST}/${guest}.exe" "${DEVICE_DIR}/devtests/${guest}.exe" >/dev/null
done
NLS_ROOT="${WINDROID_WIN11_ROOT:-${ROOT_DIR}/../iso/rootfs}"
if [[ -d "${NLS_ROOT}/Windows/System32" ]]; then
  for file in C_1252.NLS C_437.NLS C_936.NLS l_intl.nls locale.nls; do
    if [[ -f "${NLS_ROOT}/Windows/System32/${file}" ]]; then
      adb_run push "$(host_path "${NLS_ROOT}/Windows/System32/${file}")" \
        "${DEVICE_DIR}/devtestassets/Windows/System32/${file}" >/dev/null
    fi
  done
fi
adb_run shell "chmod 755 ${DEVICE_DIR}/ntkernel ${DEVICE_DIR}/devtests/*.exe"

run_raw_guest() {
  local name="$1" expect="$2" root="${3:-devtestroot}" out rc
  if [[ "${root}" == "devtestroot" ]]; then
    adb_run shell "cd ${DEVICE_DIR} && rm -rf devtestroot && mkdir -p devtestroot" >/dev/null
  fi
  out="$(adb_run shell "cd ${DEVICE_DIR} && ./ntkernel --root ./${root} --trap=seccomp ./devtests/${name}.exe 2>&1; echo __RC=\$?" | tr -d '\r')"
  rc="$(sed -n 's/^__RC=//p' <<<"${out}" | tail -1)"
  if [[ "${rc}" != "0" ]] || { [[ -n "${expect}" ]] && ! grep -q "${expect}" <<<"${out}"; } || grep -q '^FAIL ' <<<"${out}"; then
    echo "${out}"
    echo "[tests] ${name} FAILED" >&2
    exit 1
  fi
  echo "[tests] ${name} PASS"
}

run_gui_guest() {
  local out rc bmp_host
  bmp_host="$(host_path "${WORK_DIR}/device_gui.bmp")"
  adb_run shell "cd ${DEVICE_DIR} && rm -rf devtestroot && mkdir -p devtestroot" >/dev/null
  out="$(adb_run shell "cd ${DEVICE_DIR} && ./ntkernel --root ./devtestroot --trap=seccomp --dump-bmp ./devtests/gui_test.bmp ./devtests/win32k_gui_test.exe 2>&1; echo __RC=\$?" | tr -d '\r')"
  rc="$(sed -n 's/^__RC=//p' <<<"${out}" | tail -1)"
  if [[ "${rc}" != "0" ]] || ! grep -q "Milestone-2, 3A, and 3B Win32k/GDI/Thread/Registry raw primitives verified" <<<"${out}" || grep -q '^\[FAIL\]' <<<"${out}"; then
    echo "${out}"
    echo "[tests] win32k_gui_test FAILED" >&2
    exit 1
  fi
  adb_run pull "${DEVICE_DIR}/devtests/gui_test.bmp" "${bmp_host}" >/dev/null
  if command -v python3 >/dev/null 2>&1; then
    python3 - "${bmp_host}" <<'PY'
import struct
import sys

data = open(sys.argv[1], "rb").read()
assert data[:2] == b"BM", "invalid BMP signature"
off = struct.unpack_from("<I", data, 10)[0]
w, h = struct.unpack_from("<ii", data, 18)
bpp = struct.unpack_from("<H", data, 28)[0]
assert w == 1280 and abs(h) == 720 and bpp == 32, (w, h, bpp)
top_down = h < 0
height = abs(h)

def rgb(x, y):
    row = y if top_down else height - 1 - y
    i = off + (row * w + x) * 4
    b, g, r, _ = data[i:i + 4]
    return (r, g, b)

checks = {
    (250, 190): (0x00, 0x78, 0xD4),
    (460, 190): (0x10, 0xB0, 0x50),
    (820, 500): (0x10, 0x20, 0x40),
    (940, 540): (0xE0, 0x00, 0x00),
    (990, 620): (0x00, 0xE0, 0x00),
    (1004, 600): (0x1E, 0x1E, 0x1E),
    (990, 686): (0x1E, 0x1E, 0x1E),
}
for coord, expected in checks.items():
    actual = rgb(*coord)
    assert actual == expected, f"pixel {coord}: expected {expected}, got {actual}"
PY
  fi
  echo "[tests] win32k_gui_test PASS"
}

run_raw_guest lse_atomic ""
run_raw_guest abi_guest "guest_win32k_abi raw contracts verified"
run_gui_guest
run_raw_guest files "PASS NtDeviceIoControlFile"
run_raw_guest procvm "PASS NtQueryInformationProcess"
run_raw_guest setproc "PASS NtSetInformationProcess"
run_raw_guest sysinfo "PASS NtQuerySystemInformationEx" devtestassets
run_raw_guest queries "PASS NtQueryObject"
run_raw_guest wnf "PASS WNF typed query"

echo "[tests] all Android raw regression tests PASS"
