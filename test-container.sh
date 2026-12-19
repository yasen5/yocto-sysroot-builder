#!/bin/bash
# Run tests that need neither a Jetson device nor a TensorRT engine.
set -euo pipefail
cd "$(dirname "$0")"
name=${1:-cos-2027}
docker exec "$name" bash -ec '
    cd cos
    ../toolchain/run-yocto --list build/main/second_bot_main >/dev/null
    ctest --test-dir build --output-on-failure -E "^(yolo_node_test|nvjpeg_fd_decode_node_test|single_tag_rotation_test)$"
'
# This fixture hardcodes /root/constants. Overlay /root read-only for this test only.
fixture=$(mktemp -d "$PWD/fixture.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
chmod 755 "$fixture"
mkdir -p "$fixture/constants/second_bot"
docker exec "$name" cat cos/constants/second_bot/front_camera.json > "$fixture/constants/second_bot/front_camera.json"
image=$(docker inspect -f '{{.Image}}' "$name")
docker exec "$name" cat cos/build/tests/single_tag_rotation_test | \
    docker run --rm -i --mount "type=bind,source=$fixture,target=/root,readonly" "$image" \
    bash -ec 'cat >rotation-test; chmod +x rotation-test; toolchain/run-yocto ./rotation-test'
