#!/bin/sh
# Baut n8touch als statische ARMv7-Binärdatei ohne NDK (nur clang + lld).
set -e
cd "$(dirname "$0")"
clang --target=armv7a-linux-eabi -march=armv7-a -marm -mfloat-abi=soft \
  -Os -ffreestanding -fno-builtin -fno-stack-protector -nostdlib -static \
  -fuse-ld=lld -Wl,--gc-sections -Wl,-e,_start \
  -o ../assets/n8touch n8touch.c
echo "gebaut: assets/n8touch"
