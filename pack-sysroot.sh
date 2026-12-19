#!/bin/bash
# Run on the Linux SDK host. Write a compressed target sysroot to stdout.
set -euo pipefail
if [[ $# != 1 || ! -d "$1/usr/include" || ! -e "$1/usr/lib/ld-linux-aarch64.so.1" ]]; then
    echo "Usage: $0 /path/to/installed/arm64/sysroot" >&2
    exit 1
fi
tar --numeric-owner --exclude='./usr/bin/sudo' \
    --transform='flags=rh;s,^\.$,sysroot,;s,^\./,sysroot/,' \
    -C "$1" -cf - . | zstd -T4 -3 -q
