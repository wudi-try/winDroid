#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

echo "[build] Compiling ARMv8.1 LSE atomic guest test (lse_atomic.exe)..."
clang --target=aarch64-windows-msvc \
  -march=armv8.3-a \
  -ffreestanding \
  -fno-stack-protector \
  -fno-builtin \
  -mno-stack-arg-probe \
  -O2 \
  -c lse_atomic.c -o lse_atomic.obj

lld-link /subsystem:native \
  /machine:arm64 \
  /entry:NtProcessStartup \
  /nodefaultlib \
  /fixed:no \
  lse_atomic.obj \
  /out:lse_atomic.exe

echo "[build] Built lse_atomic.exe"
