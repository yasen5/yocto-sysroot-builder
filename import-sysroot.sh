#!/bin/bash
set -euo pipefail
unset CDPATH
cd "$(dirname "$0")"
archive="sysroots/${SDK_FILE:-sysroot.tar.zst}"
if [[ $# != 1 && $# != 2 ]]; then
    echo "Usage: $0 [user@linux-host] /absolute/path/to/arm64/sysroot" >&2
    exit 1
fi
mkdir -p sysroots
temp=$(mktemp "$archive.part.XXXXXX")
trap 'rm -f "$temp" "$temp.sha256"' EXIT
printf '\r[                         ]   0%%  Measuring sysroot' >&2
if [[ $# == 2 ]]; then
    printf -v command 'bash -s -- %q' "$2"
    ssh "$1" "$command" < pack-sysroot.sh > "$temp"
else
    bash pack-sysroot.sh "$1" > "$temp"
fi
printf '\r[######################## ]  99%%  Computing SHA-256' >&2
digest=$(shasum -a 256 "$temp")
printf '%s  %s\n' "${digest%% *}" "$archive" > "$temp.sha256"
mv "$temp" "$archive"
mv "$temp.sha256" "$archive.sha256"
printf '\r[#########################] 100%%  Import complete  \n' >&2
echo "Imported $archive"
