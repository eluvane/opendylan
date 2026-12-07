#!/usr/bin/env python3
"""Measure typed Richards with a staged Open Dylan compiler on Linux."""

import argparse
import hashlib
import os
import platform
import re
import shlex
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path


REPEATS = 5
SAMPLE = re.compile(r"^Time: +([0-9]+)\.([0-9]{6})\nSpace: +([0-9]+)$", re.MULTILINE)
GC_LOG_LIMIT = 64 * 1024
GC_LOG_FIELDS = (
    ("Complete collection duration", r"^Complete collection took .+$"),
    ("World-stopped marking duration", r"^World-stopped marking took .+$"),
    ("Heap and freed bytes", r"^GC #[0-9]+ freed -?[0-9]+ bytes, heap .+$"),
    ("In-use heap", r"^In-use heap: .+$"),
)


def command_output(command, **options):
    result = subprocess.run(
        command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, timeout=30, **options,
    )
    if result.returncode:
        command_line = shlex.join(map(str, command))
        raise RuntimeError(f"{command_line} exited with status {result.returncode}\n{result.stdout}")
    return result.stdout.strip()


def read_sample(output):
    matches = SAMPLE.findall(output)
    if len(matches) != 1:
        raise RuntimeError(f"Expected one Richards measurement\n{output}")
    seconds, microseconds, allocated = map(int, matches[0])
    return seconds * 1_000_000 + microseconds, allocated


def report_gc_run(executable, runtime_env, log_path):
    print("\n### Typed Richards with BDWGC logging\n", flush=True)
    capture = b""
    with tempfile.TemporaryDirectory() as temporary:
        raw_log = Path(temporary) / "bdwgc.log"
        gc_env = dict(
            runtime_env, GC_PRINT_STATS="1", GC_LOG_FILE=str(raw_log), GC_ONLY_LOG_TO_FILE="1",
        )
        try:
            elapsed, allocated = read_sample(command_output([executable], env=gc_env))
        finally:
            if raw_log.is_file():
                with raw_log.open("rb") as stream:
                    capture = stream.read(GC_LOG_LIMIT + 1)
                log_path.write_bytes(capture[:GC_LOG_LIMIT])

    print(f"- Instrumented workload elapsed {elapsed} µs, reported allocated {allocated} bytes")
    print("- Collector records cover the full process, including startup and warmup")
    if not capture:
        print("- No BDWGC collector records were captured")
        return

    print(f"- Raw collector log `{log_path.name}` contains {min(len(capture), GC_LOG_LIMIT)} bytes")
    log = capture[:GC_LOG_LIMIT].decode("utf-8", errors="replace")
    if len(capture) > GC_LOG_LIMIT:
        print(f"- Raw collector log capped at {GC_LOG_LIMIT} bytes")
        log = log.rpartition("\n")[0]
    for label, pattern in GC_LOG_FIELDS:
        records = re.findall(pattern, log, re.MULTILINE)
        if records:
            print(f"- {label}, {len(records)} captured records. Last captured `{records[-1]}`")
        else:
            print(f"- {label} was absent from the capture")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("compiler", type=Path, help="Path to the staged dylan-compiler")
    parser.add_argument("--backend", required=True, help="Back end to use for this build")
    parser.add_argument("--collector", required=True, help="Collector in the staged runtime")
    parser.add_argument("--gc-log", type=Path, help="Save a bounded BDWGC log from a separate run")
    args = parser.parse_args()

    if platform.system() != "Linux":
        parser.error("The staged Richards baseline uses Linux executables and shared libraries")
    root = os.environ.get("OPEN_DYLAN_USER_ROOT")
    target = os.environ.get("OPEN_DYLAN_TARGET_PLATFORM")
    if not root or not target:
        parser.error("Set OPEN_DYLAN_USER_ROOT and OPEN_DYLAN_TARGET_PLATFORM for the staged compiler")

    repo = Path(__file__).resolve().parents[2]
    compiler = args.compiler.resolve(strict=True)
    build_root = Path(root).resolve(strict=True)
    executable = build_root / "bin" / "typed-richards"
    library = build_root / "lib" / "libtyped-richards.so"
    lid = Path("testing/benchmarks/richards/typed-richards.lid")
    build = [compiler, "-build", "-jobs", "1", "-back-end", args.backend, str(lid)]
    build_env = dict(os.environ, OPEN_DYLAN_USER_ROOT=str(build_root))
    for option in ("GC_PRINT_STATS", "GC_PRINT_VERBOSE_STATS", "GC_LOG_FILE"):
        build_env.pop(option, None)
    version = command_output([compiler, "-shortversion"], env=build_env)
    revision = command_output(["git", "rev-parse", "HEAD"], cwd=repo)
    digest = hashlib.sha256(compiler.read_bytes()).hexdigest()
    cpu_info = Path("/proc/cpuinfo").read_text(encoding="utf-8")
    model = re.search(r"^model name[ \t]*:[ \t]*(.+)$", cpu_info, re.MULTILINE)
    cpu_model = model[1] if model else platform.machine()

    print("### Typed Richards baseline\n")
    print(f"- Workload source `{revision}`, compiler `{version}`, executable SHA-256 `{digest}`")
    print(f"- Target `{target}`, back end `{args.backend}`, collector `{args.collector}`")
    print(f"- Host {cpu_model}, {len(os.sched_getaffinity(0))} available logical CPUs, {platform.release()}")
    print(f"- Build from `sources/` with `{shlex.join(map(str, build))}` and default tight mode")
    print(f"- Prior workload artifacts present `{executable.exists() or library.exists()}`", flush=True)

    started = time.perf_counter()
    subprocess.run(
        build, cwd=repo / "sources", env=build_env, stdout=sys.stderr,
        check=True, timeout=180,
    )
    print(f"- Build and link elapsed {time.perf_counter() - started:.3f} s using the staged libraries")

    size_tool = shutil.which("size")
    for image in (executable, library):
        image_bytes = image.stat().st_size
        if size_tool:
            sections = command_output([size_tool, "-A", image])
            text = re.search(r"^\.text\s+(\d+)", sections, re.MULTILINE)
            if not text:
                raise RuntimeError(f"{image} has no .text size\n{sections}")
            print(f"- `{image.name}` file size {image_bytes} bytes, `.text` {text[1]} bytes")
        else:
            print(f"- `{image.name}` file size {image_bytes} bytes (`size` unavailable)")

    runtime_env = build_env.copy()
    library_paths = [str(library.parent), runtime_env.get("LD_LIBRARY_PATH")]
    runtime_env["LD_LIBRARY_PATH"] = os.pathsep.join(filter(None, library_paths))
    samples = [read_sample(command_output([executable], env=runtime_env)) for _ in range(REPEATS)]

    print("\nEach process checks one warmup and ten measured iterations.\n")
    print("| Sample | Elapsed µs | Reported allocated bytes |")
    print("| --- | ---: | ---: |")
    for index, (elapsed, allocated) in enumerate(samples, 1):
        print(f"| {index} | {elapsed} | {allocated} |")
    elapsed_spread, allocated_spread = (
        f"{min(series)} / {statistics.median(series)} / {max(series)}"
        for series in zip(*samples)
    )
    print(f"| Min / median / max | {elapsed_spread} | {allocated_spread} |")

    if args.gc_log and args.collector == "BDW_GC":
        report_gc_run(executable, runtime_env, args.gc_log)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"Richards baseline failed. {error}") from error
