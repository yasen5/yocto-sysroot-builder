FROM ubuntu@sha256:3131b4cc82a783df6c9df078f86e01819a13594b865c2cad47bd1bca2b7063bb
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    build-essential cmake ninja-build git ca-certificates curl python3 pkg-config file \
    openssh-client rsync unzip xz-utils zstd zsh && rm -rf /var/lib/apt/lists/*
ARG WORK=/workspace
RUN mkdir -p "$WORK" && chown ubuntu:ubuntu "$WORK"
WORKDIR $WORK
ARG SDK_FILE=sysroot.tar.zst
# Open the private mktemp archive as root, but extract its contents as ubuntu.
RUN --mount=type=bind,source=sysroots/${SDK_FILE},target=sdk.tar.zst \
    runuser -u ubuntu -- tar --zstd -xf - --no-same-owner --exclude='*/.debug' sysroot < sdk.tar.zst
USER ubuntu
RUN --mount=type=bind,source=sdk/gtest.tar.gz,target=gtest.tar.gz \
    --mount=type=bind,source=sdk/ix.tar.gz,target=ix.tar.gz \
    mkdir -p deps/gtest deps/ix && tar xzf gtest.tar.gz -C deps/gtest --strip-components=1 && \
    tar xzf ix.tar.gz -C deps/ix --strip-components=1
COPY --chown=ubuntu:ubuntu toolchain/ toolchain/
COPY --chown=ubuntu:ubuntu scripts/ scripts/
RUN cmake --toolchain "$PWD/toolchain/toolchain.cmake" -S scripts/check -B check -G Ninja -Wno-dev && \
    cmake --build check --parallel 6 && toolchain/run-yocto check/check && \
    cp check/opencv-cuda-smoke ./opencv-cuda-smoke && \
    python3 scripts/audit-runtime.py --build check && rm -rf check
