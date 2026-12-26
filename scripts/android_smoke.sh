#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DEVICE_DIR="/data/local/tmp/wd"
SERIAL=""
SKIP_BUILD=0
PUSH_ROOTFS=0
RUN_SESSION=0
PORT="${FORWARD_PORT:-8080}"

usage() {
  cat <<EOF
Usage: $0 [options]
  --device <serial>   Target adb serial (default: first online device)
  --skip-build        Reuse existing build-android/ntkernel
  --push-rootfs       Push local rootfs (WINDROID_WIN11_ROOT or ../iso/rootfs) first
  --session           Also run root session launcher multi-window GUI smoke test
  --port <port>       Local/device loopback port for --session (default: 8080)
  -h, --help          Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --device) SERIAL="$2"; shift 2 ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    --push-rootfs) PUSH_ROOTFS=1; shift ;;
    --session) RUN_SESSION=1; shift ;;
    --port) PORT="$2"; shift 2 ;;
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
  echo "[smoke] adb not found in PATH or Android SDK platform-tools" >&2
  exit 1
fi

if [[ -z "${SERIAL}" ]]; then
  SERIAL="$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')"
fi
if [[ -z "${SERIAL}" ]]; then
  echo "[smoke] no online adb device found" >&2
  exit 1
fi
echo "[smoke] device: ${SERIAL}"

adb_run() {
  if [[ -n "${MSYSTEM:-}" ]]; then
    MSYS_NO_PATHCONV=1 adb -s "${SERIAL}" "$@"
  else
    adb -s "${SERIAL}" "$@"
  fi
}

if [[ "${SKIP_BUILD}" -eq 0 ]]; then
  bash "${ROOT_DIR}/scripts/build_arm64.sh" android
fi
KERNEL="${ROOT_DIR}/build-android/ntkernel"
if [[ ! -f "${KERNEL}" ]]; then
  echo "[smoke] missing ${KERNEL}; run without --skip-build first" >&2
  exit 1
fi

adb_run shell "mkdir -p ${DEVICE_DIR}"
adb_run push "$(host_path "${KERNEL}")" "${DEVICE_DIR}/ntkernel" >/dev/null
adb_run shell "chmod 755 ${DEVICE_DIR}/ntkernel"

if [[ "${PUSH_ROOTFS}" -eq 1 ]]; then
  LOCAL_ROOTFS="${WINDROID_WIN11_ROOT:-${ROOT_DIR}/../iso/rootfs}"
  if [[ ! -d "${LOCAL_ROOTFS}" ]]; then
    echo "[smoke] local rootfs not found at ${LOCAL_ROOTFS}" >&2
    exit 1
  fi
  adb_run push "$(host_path "${LOCAL_ROOTFS}")" "${DEVICE_DIR}/" >/dev/null
fi
if ! adb_run shell "[ -f ${DEVICE_DIR}/rootfs/Windows/System32/ntdll.dll ]"; then
  echo "[smoke] device rootfs missing; extract it and rerun with --push-rootfs" >&2
  exit 1
fi

echo "[smoke] running cmd.exe /c ver"
VER_OUT="$(adb_run shell "cd ${DEVICE_DIR} && ./ntkernel --trap=seccomp --root ./rootfs --ntdll ./rootfs/Windows/System32/ntdll.dll --boot-ntdll ./rootfs/Windows/System32/cmd.exe \$(printf '/%s' c) ver 2>&1; echo EXIT=\$?" | tr -d '\r')"
if ! grep -q "Microsoft Windows" <<<"${VER_OUT}" || ! grep -q "EXIT=0" <<<"${VER_OUT}"; then
  echo "${VER_OUT}"
  echo "[smoke] cmd.exe /c ver FAILED" >&2
  exit 1
fi
echo "[smoke] cmd.exe /c ver PASS"

if [[ "${RUN_SESSION}" -eq 1 ]]; then
  echo "[smoke] starting root session launcher on port ${PORT}"
  SERVER_LOG="${DEVICE_DIR}/gui_session.log"
  adb_run shell "/sbin/su -c 'cd ${DEVICE_DIR} && mkdir -p sess && rm -f sess/desktop.sock && (./ntkernel --server ./sess/desktop.sock --listen 127.0.0.1:${PORT} --launcher --root ./rootfs --trap=seccomp --timeout 300 > ${SERVER_LOG} 2>&1 &); sleep 1; echo started'" >/dev/null

  cleanup_session() {
    adb_run shell "/sbin/su -c 'pkill -x ntkernel 2>/dev/null || true'" >/dev/null 2>&1 || true
    adb_run forward --remove "tcp:${PORT}" >/dev/null 2>&1 || true
  }
  trap cleanup_session EXIT

  adb_run forward "tcp:${PORT}" "tcp:${PORT}" >/dev/null
  BASE="http://127.0.0.1:${PORT}"
  READY=0
  for _ in $(seq 1 20); do
    if curl -fsS -m 2 "${BASE}/status.json" >/dev/null 2>&1; then
      READY=1
      break
    fi
    sleep 1
  done
  if [[ "${READY}" -ne 1 ]]; then
    echo "[smoke] session HTTP server did not become ready" >&2
    exit 1
  fi

  for app in winver notepad regedit; do
    RESP="$(curl -fsS -m 15 -X POST -H 'X-WinDroid-Viewer: 1' "${BASE}/input?op=launch&app=${app}")"
    if ! grep -q '"ok":true' <<<"${RESP}"; then
      echo "[smoke] launching ${app} failed: ${RESP}" >&2
      exit 1
    fi
    sleep 4
  done

  STATUS="$(curl -fsS -m 10 "${BASE}/status.json")"
  WINDOW_COUNT="$(grep -o '"hwnd"' <<<"${STATUS}" | wc -l | tr -d ' ')"
  if [[ "${WINDOW_COUNT}" -lt 3 ]]; then
    echo "${STATUS}"
    echo "[smoke] expected at least 3 windows, got ${WINDOW_COUNT}" >&2
    exit 1
  fi

  mkdir -p "${ROOT_DIR}/build-android/smoke"
  FRAME="${ROOT_DIR}/build-android/smoke/device_session_smoke.bmp"
  curl -fsS -m 20 -o "$(host_path "${FRAME}")" "${BASE}/frame.bmp"
  if [[ "$(head -c 2 "${FRAME}")" != "BM" ]] || [[ "$(wc -c < "${FRAME}" | tr -d ' ')" -lt 100000 ]]; then
    echo "[smoke] invalid frame captured at ${FRAME}" >&2
    exit 1
  fi
  echo "[smoke] session launcher PASS (windows=${WINDOW_COUNT}, frame=${FRAME})"
  cleanup_session
  trap - EXIT
fi

echo "[smoke] all checks PASS"
