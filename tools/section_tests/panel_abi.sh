#!/bin/bash
# bash panel_abi.sh /path/to/Port5
set -eu
src=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
flags=(-I"$src/native" -ffreestanding -fno-stack-protector -fvisibility=hidden -fPIC -ffunction-sections -fdata-sections -O3 -ffp-contract=fast -fno-math-errno -fuse-ld=lld -Wl,--gc-sections)
cd "$here"
clang "${flags[@]}" -DHOST panel_abi.c -o panel-host
./panel-host
for arch in arm64 arm32;do
 if [ "$arch" = arm64 ];then
  target=(--target=aarch64-linux-android24)
  emulator=qemu-aarch64
 else
  target=(--target=armv7a-linux-androideabi24 -mfpu=neon -mfloat-abi=softfp -fomit-frame-pointer)
  emulator=qemu-arm
 fi
 clang "${flags[@]}" "${target[@]}" -nostdlib -static -Wl,-e,_start panel_abi.c -o "panel-$arch"
 "$emulator" "./panel-$arch"
 echo "$arch checks passed in QEMU"
done
