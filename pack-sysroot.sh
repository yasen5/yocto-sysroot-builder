#!/bin/bash
# Run on the Linux SDK host. Write a compressed target sysroot to stdout.
set -euo pipefail
if [[ $# != 1 || ! -d "$1/usr/include" || ! -e "$1/usr/lib/ld-linux-aarch64.so.1" ]]; then
    echo "Usage: $0 /path/to/installed/arm64/sysroot" >&2
    exit 1
fi
# Estimate the uncompressed stream size. Tar adds headers and padding, so
# reserve the last two percent for the checksum and final rename.
cd -- "$1"
size=$(du -sb --exclude='./usr/bin/sudo' .)
export sysroot_bytes=${size%%[[:space:]]*}
# GNU tar writes 20 blocks of 512 bytes per record by default.
interval=$((sysroot_bytes / (100 * 10240) + 1))
tar --numeric-owner --exclude='./usr/bin/sudo' \
    --checkpoint="$interval" --checkpoint-action='exec=
        percent=$((TAR_CHECKPOINT * 10240 * 98 / sysroot_bytes))
        if [ "$percent" -gt 98 ]; then percent=98; fi
        filled=$((percent / 4))
        printf "\r[%.*s%*s] %3d%%  Importing sysroot" \
            "$filled" "#########################" "$((25 - filled))" "" "$percent" >&2
    ' \
    --transform='flags=rh;s,^\.$,sysroot,;s,^\./,sysroot/,' \
    -cf - . | zstd -T4 -3 -q
