#!/bin/bash
set -euo pipefail
unset CDPATH
cd -P "$(dirname "$0")"

if (( $# > 2 )); then
    echo "Usage: $0 [container-name [checkout-directory]]" >&2
    exit 1
fi
if (( $# == 2 )); then
    checkout=$2
else
    shopt -s nullglob
    presets=(*/CMakePresets.json cos-worktrees/*/CMakePresets.json)
    if (( ${#presets[@]} != 1 )); then
        echo "Expected one checkout with CMakePresets.json. Use: $0 NAME DIRECTORY" >&2
        exit 1
    fi
    checkout=${presets[0]%/*}
fi
if [[ ! -f "$checkout/CMakePresets.json" || ! -f "$checkout/CMakeLists.txt" ]]; then
    echo "Missing CMakePresets.json or CMakeLists.txt in $checkout" >&2
    exit 1
fi
checkout=$(cd -P -- "$checkout" && pwd)
mkdir -p cos-worktrees
set -f
name=${1:-cos-2027}
set --
for port in ${PORTS-3000 5000 6006 8080 8888 5678 2222:22}; do
    set -- "$@" --publish "127.0.0.1:${port%:*}:${port#*:}"
done
if [[ -n ${SSH_AGENT_SOCKET:-} ]]; then
    set -- "$@" --mount "type=bind,src=$SSH_AGENT_SOCKET,dst=/run/ssh-agent.sock" \
        --env SSH_AUTH_SOCK=/run/ssh-agent.sock
fi
if [[ -n ${SSH_KNOWN_HOSTS:-} ]]; then
    set -- "$@" --mount "type=bind,src=$SSH_KNOWN_HOSTS,dst=/root/.ssh/known_hosts,readonly"
fi
exec docker run -d --name "$name" --platform linux/arm64 \
    --init --restart unless-stopped --shm-size=8g --user 0:0 --workdir /workspace \
    --mount "type=bind,src=$checkout,dst=/workspace/cos" \
    --mount "type=bind,src=$PWD/cos-worktrees,dst=/workspace/cos-worktrees" \
    --env GIT_CONFIG_COUNT=2 \
    --env GIT_CONFIG_KEY_0=safe.directory --env GIT_CONFIG_VALUE_0=/workspace/cos \
    --env GIT_CONFIG_KEY_1=safe.directory --env 'GIT_CONFIG_VALUE_1=/workspace/cos-worktrees/*' \
    "$@" --cap-add=SYS_PTRACE \
    "${IMAGE:-wpilib-sysroot:2027}" sleep infinity
