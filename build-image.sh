#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p sdk
archive="sysroots/${SDK_FILE:-sysroot.tar.zst}"
if [[ ! -s "$archive" ]]; then
    echo "Place the official Yocto sysroot archive at $archive and rerun." >&2
    exit 1
fi
read -r digest _ < "$archive.sha256"
printf '%s  %s\n' "$digest" "$archive" | shasum -a 256 -c -
fetch() {
    local path="sdk/$1.tar.gz"
    if [[ ! -s "$path" ]]; then
        curl -fsSL --retry 3 "https://codeload.github.com/$2/tar.gz/$3" -o "$path.part"
        mv "$path.part" "$path"
    fi
}
fetch gtest google/googletest 03597a01ee50ed33e9dfd640b249b4be3799d395
fetch ix machinezone/IXWebSocket 64fae7676bd8fe31f7cb4bcde7a6841892dad65e
shasum -a 256 -c sdk.sha256
docker build --platform linux/arm64 --progress=plain -t "${IMAGE:-wpilib-sysroot:2027}" --build-arg "SDK_FILE=${archive#sysroots/}" "$@" .
