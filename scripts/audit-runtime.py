#!/usr/bin/env python3
"""Audit the target ELF dependency closure and compare it with an Orin."""
import argparse
import hashlib
import os
import pathlib
import re
import shlex
import subprocess
import sys

WORKSPACE = pathlib.Path(__file__).resolve().parent.parent
SYSROOT = WORKSPACE / "sysroot"
CUDA_ROOT = pathlib.Path(subprocess.check_output([str(WORKSPACE / "toolchain/cuda-root")], text=True).strip())
LIB_DIRS = [SYSROOT / "usr/lib", CUDA_ROOT / "lib",
            *sorted(SYSROOT.glob("opt/nvidia/vpi*/lib/aarch64-linux-gnu"))]


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def dynamic(path):
    result = subprocess.run(["readelf", "-d", str(path)], capture_output=True, text=True)
    return result.stdout if result.returncode == 0 else ""


def audit(build, remote):
    targets = sorted(path for directory in ("main", "tools", "examples", "tests")
                     for path in (build / directory).glob("*")
                     if path.is_file() and path.stat().st_mode & 0o111 and dynamic(path))
    targets.extend(sorted({path.resolve() for path in LIB_DIRS[0].glob("libopencv*.so")
                           if path.is_file()}))
    targets.extend(path for path in (build / "check", WORKSPACE / "opencv-cuda-smoke")
                   if path.is_file() and dynamic(path))
    if not targets:
        raise SystemExit("No ELF targets found")
    errors = []
    paths = {}
    visited = set()
    pending = targets[:]
    # Traverse DT_NEEDED even if the loader stops at an earlier missing library.
    while pending:
        path = pending.pop()
        if path in visited:
            continue
        visited.add(path)
        info = dynamic(path)
        if path.is_relative_to(SYSROOT):
            paths[str(path.relative_to(SYSROOT))] = path
        for name in re.findall(r"\(NEEDED\).*?\[(.*?)\]", info):
            found = next((root / name for root in LIB_DIRS + [build / "lib"]
                          if (root / name).is_file()), None)
            if found is None:
                errors.append(f"Missing dependency: {path.name}: {name}")
            else:
                pending.append(found)
    # Verify the actual target loader's resolution, including ABI version checks.
    loader = SYSROOT / "usr/lib/ld-linux-aarch64.so.1"
    library_path = ":".join(str(path) for path in LIB_DIRS + [build / "lib"])
    for target in targets:
        result = subprocess.run(
            [str(loader), "--inhibit-cache", "--library-path", library_path, str(target)],
            capture_output=True, text=True,
            env={**os.environ, "LD_TRACE_LOADED_OBJECTS": "1", "LD_WARN": "1", "LD_BIND_NOW": "1"})
        for line in (result.stdout + result.stderr).splitlines():
            if "not found" in line or "undefined symbol" in line:
                errors.append(f"{target.name}: {line.strip()}")
        if result.returncode:
            errors.append(f"{target.name}: {result.stderr.strip()}")
        for resolved in re.findall(r"=> (/\S+)", result.stdout):
            path = pathlib.Path(resolved).resolve()
            if not (path.is_relative_to(SYSROOT) or path.is_relative_to(build)):
                errors.append(f"Host library: {target.name}: {resolved}")

    print(f"Scanned {len(targets)} ELF targets and {len(paths)} runtime library paths")
    if remote:
        if not re.fullmatch(r"root@[A-Za-z0-9][A-Za-z0-9.-]*", remote):
            raise SystemExit("Expected an SSH target such as root@10.99.72.11")
        command = 'while IFS= read -r p; do if test -f "/$p"; then sha256sum "/$p"; else echo "MISSING $p"; fi; done'
        result = subprocess.run(["ssh", remote, command], input="\n".join(sorted(paths)) + "\n",
                                capture_output=True, text=True, check=True)
        matches = 0
        compared = set()
        for line in result.stdout.splitlines():
            if line.startswith("MISSING "):
                name = line.removeprefix("MISSING ")
                compared.add(name)
                errors.append(f"Missing on {remote}: {name}")
                continue
            checksum, path = line.split(maxsplit=1)
            name = path.lstrip("/")
            compared.add(name)
            if name not in paths or digest(paths[name]) != checksum:
                errors.append(f"Different on {remote}: {name}")
            else:
                matches += 1
        for name in paths.keys() - compared:
            errors.append(f"No checksum response from {remote}: {name}")
        print(f"{matches} library paths match {remote} byte for byte")
        remote_dirs = ["/" + str(path.relative_to(SYSROOT)) for path in LIB_DIRS]
        inventory = subprocess.run(
            ["ssh", remote, "find " + shlex.join(remote_dirs) +
             " -name .debug -prune -o \\( -name '*.so' -o -name '*.so.*' \\) -print"],
            capture_output=True, text=True, check=True)
        runtime_paths = inventory.stdout.splitlines()
        for name in runtime_paths:
            local = SYSROOT / name.lstrip("/")
            if not (local.exists() or local.is_symlink()):
                errors.append(f"Orin runtime library missing from sysroot: {name}")
        print(f"Compared {len(runtime_paths)} Orin runtime library and plugin paths")
    for error in sorted(set(errors)):
        print(error, file=sys.stderr)
    return bool(errors)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", type=pathlib.Path, default=WORKSPACE / "cos/build")
    parser.add_argument("--remote")
    args = parser.parse_args()
    sys.exit(audit(args.build.resolve(), args.remote))
