#!/bin/sh
# Run from the project directory with Clang and ld.lld (LLVM 19).
set -eu
for arch in arm64 arm32 x86_64
do
    case "$arch" in
        arm64) target="--target=aarch64-linux-android24" ;;
        arm32) target="--target=armv7a-linux-androideabi24 -mfpu=neon -mfloat-abi=softfp" ;;
        x86_64) target="--target=x86_64-linux-gnu" ;;
    esac
    lib="libsever.$arch.so"
    clang $target -ffreestanding -fno-stack-protector -fvisibility=hidden -nostdlib -shared -fPIC -O3 -ffp-contract=fast -fno-math-errno -fuse-ld=lld -Wl,-z,defs,-z,max-page-size=16384,-soname,"$lib" native/sever.c -o "native/$lib"
done
