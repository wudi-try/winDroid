#!/usr/bin/env bash
set -euo pipefail
src=$(realpath "$(dirname "$0")")
cd "$src/../.."
win=$(realpath "${1:-${WINDROID_WIN11_ROOT:-rootfs}}")
kernel=$(realpath "${2:-build-arm64/ntkernel}")
test -s "$win/Windows/Fonts/marlett.ttf"
test -s "$win/Windows/Fonts/segoeui.ttf"
test -s "$win/Windows/System32/gdi32full.dll"
unset WINDROID_SESSION
umask 077
ulimit -c 0
tmp=$(mktemp -d "$(dirname "$kernel")/gdi_font_data.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp" TEMP="$tmp" TMP="$tmp"
cd "$tmp"
printf '%s\n' 'LIBRARY ntdll.dll' EXPORTS NtWriteFile NtTerminateProcess >nt.def
printf '%s\n' 'LIBRARY gdi32full.dll' EXPORTS CreateCompatibleDC \
    CreateFontIndirectW SelectObject GetFontData >gdi.def
llvm-dlltool -m arm64 -d nt.def -l nt.lib
llvm-dlltool -m arm64 -d gdi.def -l gdi.lib
clang --target=aarch64-windows-msvc -ffixed-x18 -ffreestanding -fno-stack-protector \
    -fno-builtin -mno-stack-arg-probe -Wall -Wextra -Werror -O2 \
    -c "$src/guest.c" -o guest.obj
lld-link /entry:Entry /subsystem:console /machine:arm64 /nodefaultlib \
    /out:fontdata.exe guest.obj nt.lib gdi.lib
runner=()
if [[ $(uname -m) != aarch64 ]]; then
    runner=("$(command -v qemu-aarch64-static || command -v qemu-aarch64)")
fi
ulimit -f 4096
out=$(timeout -k 1 30 "${runner[@]}" "$kernel" --root "$win" \
    --trap=patch --boot-ntdll "$tmp/fontdata.exe" 2>&1)
echo "$out"
grep -q "FONTDATA PASS" <<< "$out"
