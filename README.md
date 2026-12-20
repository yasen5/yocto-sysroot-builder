# COS Yocto ARM64 Docker builder

Build COS for Jetson Orin using the target sysroot exported by the official
Yocto SDK. The Linux ARM64 container provides build tools, a CMake toolchain,
pinned GoogleTest and IXWebSocket sources, and a dependency audit. It uses the
SDK libraries, headers and package configurations directly.

## 1. Prerequisites

- A successful `demo-image-full` Yocto image and SDK from the same build.
- A Linux machine on which the Yocto SDK can be installed, with GNU tar,
  Bash and zstd. The SDK installer runs on the architecture named in its
  filename, currently x86-64.
- Docker with BuildKit and Linux ARM64 support (native or emulated), Git,
  Bash, curl and shasum on the development machine. On x86-64 Linux, configure
  ARM64 emulation before building. Docker Desktop supports ARM64 containers.
- Enough free space for the compressed archive, extracted sysroot and Docker
  build cache. The December 19, 2026 release is approximately 7 GB compressed
  and 19 GB uncompressed. Allow at least 30 GB of free Docker storage.
- A COS checkout supporting the `wpilib-2027` preset.

Initialize the builder submodule from the Yocto repository root.

```sh
git submodule update --init sysroot-builder
cd sysroot-builder
```

You can also clone this repository independently. Keep the sysroot archive
compressed in the local `sysroots/` directory until Docker extracts it on
Linux, where case-sensitive filenames and symbolic links are preserved.

## 2. Build and install the official Yocto SDK

On the configured Linux Yocto build host, generate both artifacts from the
same configuration. For the COS Orin image, run the following in the
configured BitBake shell.

```sh
bitbake demo-image-full
bitbake demo-image-full -c populate_sdk
```

The SDK installer is in `build/tmp/deploy/sdk/`. Select the
`demo-image-full` installer for the desired machine and host architecture.
For the current Orin SDK, from the Yocto repository root on x86-64 Linux:

```sh
bash build/tmp/deploy/sdk/tegrademo-glibc-x86_64-demo-image-full-aarch64-p3768-0000-p3767-0001-toolchain-6.2+snapshot.sh \
  -y -d "$PWD/sysroots/cos"
```

Use an empty destination for each SDK release. The installed ARM64 target
sysroot is `sysroots/cos/sysroots/aarch64-oe4t-linux` relative to the Yocto
repository root. Supply its absolute path in the next step. The SDK's host
sysroot and installer are useful for cross-compiling on Linux but are
unnecessary for the Docker builder.

The target sysroot must contain matching runtime libraries and development
files, including libc, CUDA with ARM64 nvcc, OpenCV CUDA modules, TensorRT,
VPI, Jetson multimedia, WPILib, fields and AprilTag. Missing development
files or runtime dependencies should be resolved in the Yocto build so the
SDK and the flashed device remain compatible.

## 3. Import the installed target sysroot

From the builder directory on the development machine, import an installed
target sysroot from Linux over SSH.

```sh
./import-sysroot.sh user@build-host /path/to/yocto/sysroots/cos/sysroots/aarch64-oe4t-linux
```

If Docker and the installed SDK are on the same Linux machine, from the
builder submodule use:

```sh
./import-sysroot.sh "$(realpath ../sysroots/cos/sysroots/aarch64-oe4t-linux)"
```

The import streams the target sysroot into the builder's local
`sysroots/sysroot.tar.zst` and writes its SHA-256 checksum. The progress bar
on stderr estimates completion from uncompressed bytes processed on the SDK
host and reaches 100% once both files are in place. The import
preserves hard links, symbolic links and case, including nested libraries
and headers. The target sudo executable is
omitted because it is unnecessary for compilation and may be unreadable
to the SDK owner. A failed import leaves the previous archive available.

To retain multiple releases, choose an archive filename with `SDK_FILE`:

```sh
SDK_FILE=yocto-20261219.tar.zst ./import-sysroot.sh user@build-host /path/to/yocto/sysroots/cos/sysroots/aarch64-oe4t-linux
SDK_FILE=yocto-20261219.tar.zst ./build-image.sh
```

Alternatively, copy an already imported archive and its accompanying
`.sha256` file into `sysroots/`. If upgrading from an older builder, move existing
sysroot archives and their accompanying checksums from `sdk/` into
`sysroots/`. The archive must contain a top-level `sysroot/` directory. The
checksum file's first field is the SHA-256 digest.
The remaining fields are ignored, so the archive and checksum can be renamed
together.

The archive, checksums, fetched dependency sources, local checkouts and logs
are ignored by Git. Keep the corresponding Yocto flash image and official
release checksums separately for deployment.

## 4. Build the Docker image

```sh
./build-image.sh
```

The script verifies the imported archive and fetches and verifies pinned
GoogleTest and IXWebSocket sources. Docker extracts the sysroot, excluding
separate `.debug` symbol directories to reduce the image size. The image
build compiles C++ and CUDA smoke executables, runs the CPU smoke check using
the target loader, and audits OpenCV and the smoke executables for missing
libraries, undefined symbols and host-library dependencies.

The default tag is `wpilib-sysroot:2027`. Set `IMAGE` consistently for
build and run commands to keep separate images for different SDK releases.
The builder detects the installed CUDA toolkit and VPI package paths.
The pinned Ubuntu base supplies GCC 15. If a future CUDA or WPILib release
requires a different host compiler, update the base and toolchain together.

## 5. Build COS

Use an existing COS checkout with initialized submodules or clone one:

```sh
git clone --recurse-submodules https://github.com/frc971/cos.git cos
PORTS="" ./run-container.sh cos-2027 cos
docker exec -it cos-2027 bash
```

Check out a COS revision compatible with the SDK and containing the
`wpilib-2027` preset before building. Inside the container:

```sh
cd /workspace/cos
cmake --preset wpilib-2027
cmake --build build
```

For an existing checkout, select a fresh checkout or move its old build
directory aside before configuring against a different SDK. The preset uses
`/workspace/toolchain` and `/workspace/deps`; the checkout is mounted at
`/workspace/cos`. Source edits and build outputs persist on the host.
The container runs as root.

The launcher also accepts an absolute checkout path outside the builder
directory. With no explicit path, it locates a single checkout with
`CMakePresets.json` immediately under the builder or `cos-worktrees/`.
Specify the name and checkout explicitly when using multiple checkouts.

By default the launcher publishes ports 3000, 5000, 6006, 8080, 8888 and
5678 on loopback and maps host port 2222 to container port 22. Set
`PORTS=""` to disable publishing or specify a space-separated list such as
`PORTS="8889:8888 3000"`. Resume a stopped container with
`docker start cos-2027`. Recreate it to pick up a new image.

## 6. Verify and deploy

Run the CPU test suites from the development host after building COS:

```sh
./test-container.sh cos-2027
```

Run the complete dependency audit inside the container:

```sh
/workspace/scripts/audit-runtime.py --build /workspace/cos/build
```

The CPU test script excludes device-dependent NVJPEG and YOLO tests and
runs the rotation test separately with its camera configuration fixture.
YOLO tests need a TensorRT engine and Jetson NVJPEG tests need compatible
hardware. Run individual binaries through the target loader, for example
`/workspace/toolchain/run-yocto /workspace/cos/build/tests/log_fields_test`.

Flash the physical Orin with the image from the same Yocto build, following
the parent repository's flashing instructions. For SSH deployment, use the
SSH agent and known-hosts file available on the development machine.
On Linux, for example:

```sh
SSH_AGENT_SOCKET="$SSH_AUTH_SOCK" SSH_KNOWN_HOSTS="$HOME/.ssh/known_hosts" \
  PORTS="" ./run-container.sh cos-deploy cos
docker exec -it cos-deploy bash
cd /workspace/cos
cmake --preset wpilib-2027
cmake --build build
cmake --build build --target dev-orin
```

On Docker Desktop, the agent socket may be
`/run/host-services/ssh-auth.sock`. The deployment target uses
`root@dev-orin`; ensure it points to the intended device flashed with the
matching image. From the container, compare runtime libraries with the Orin
and run the GPU smoke test on the device.

```sh
/workspace/scripts/audit-runtime.py --build /workspace/cos/build --remote root@dev-orin
scp /workspace/opencv-cuda-smoke root@dev-orin:/tmp/
ssh root@dev-orin /tmp/opencv-cuda-smoke
```

For future sysroots, repeat steps 2–6 with the new matching image and SDK.
The December 19, 2026 `demo-image-full` build passed the builder smoke
checks without local SDK modifications.
