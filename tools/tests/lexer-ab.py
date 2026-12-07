#!/usr/bin/env python3
"""Compare two get-token implementations with the staged Linux compiler."""

import argparse
import hashlib
import os
import platform
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path


DEFAULT_BASE = "15e2088a78d7deb3cf6fc7b88a0856fa1d7b497a"
READER = Path("sources/dfmc/reader")
LIBRARY = "libdfmc-reader.so"
GET_TOKEN = re.compile(
    rb"^define function get-token\r?\n.*?^end function get-token;(?=\r?$)", re.M | re.S,
)
SAMPLE = re.compile(r"lexer-ab (\d+) (\d+) (\d+)")
PAIRS = 8


def output(command, **options):
    return subprocess.check_output(command, timeout=30, **options)


def get_token(source):
    matches = GET_TOKEN.findall(source)
    if len(matches) != 1:
        raise RuntimeError("Expected one get-token definition")
    return matches[0]


def sha256(contents):
    return hashlib.sha256(contents).hexdigest()


def build(compiler, workspace, stage, target):
    root = workspace / "build-root"
    # Dependencies absent from these registries resolve to the staged databases.
    env = dict(
        os.environ,
        OPEN_DYLAN_USER_ROOT=str(root),
        OPEN_DYLAN_USER_INSTALL=str(root),
        OPEN_DYLAN_USER_BUILD=str(root / "build"),
        OPEN_DYLAN_USER_REGISTRIES=str(workspace / "registry"),
        OPEN_DYLAN_RELEASE_INSTALL=str(stage),
        OPEN_DYLAN_RELEASE_REGISTRIES=str(workspace / "installed-registries"),
    )
    env.pop("OPEN_DYLAN_USER_PROJECTS", None)
    # Jam uses the isolated user directory for its native link search path.
    env["LIBRARY_PATH"] = os.pathsep.join(filter(None, (str(stage / "lib"), env.get("LIBRARY_PATH"))))
    subprocess.run(
        [compiler, "-build", "-jobs", "1", "-back-end", "llvm", target],
        cwd=workspace, env=env, stdout=sys.stderr, check=True, timeout=120,
    )
    return root


def build_variant(compiler, repo, stage, workspace, source):
    shutil.copytree(repo / READER, workspace / "reader", ignore=shutil.ignore_patterns("tests", "*.hdp"))
    (workspace / "reader" / "lexer.dylan").write_bytes(source)
    registry = workspace / "registry" / "generic"
    registry.mkdir(parents=True)
    (registry / "dfmc-reader").write_text("abstract://dylan/reader/reader.lid\n")
    started = time.perf_counter()
    root = build(compiler, workspace, stage, "dfmc-reader")
    elapsed = time.perf_counter() - started
    library = root / "lib" / LIBRARY
    installed = sorted(path.name for path in library.parent.glob("*.so"))
    if installed != [LIBRARY]:
        raise RuntimeError(f"Expected a fresh reader build with staged dependencies, got {installed}")
    digest = sha256(library.read_bytes())
    sections = output(["size", "-A", library], text=True)
    text_size = re.search(r"^\.text\s+(\d+)", sections, re.M)
    if not text_size:
        raise RuntimeError(f"{library} has no .text size\n{sections}")
    shutil.copytree(Path(__file__).with_suffix(""), workspace / "workload")
    build(compiler, workspace, stage, "workload/lexer-ab.lid")
    if sha256(library.read_bytes()) != digest:
        raise RuntimeError(f"Building the workload changed {library}")

    executable = root / "bin" / "lexer-ab"
    directories = (library.parent, stage / "lib")
    env = dict(os.environ, LD_LIBRARY_PATH=os.pathsep.join(map(str, directories)))
    loaded = output(["ldd", executable], text=True, env=env)
    match = re.search(rf"^\s*{re.escape(LIBRARY)}\s+=>\s+(.+?)\s+\(0x[0-9a-f]+\)$", loaded, re.M)
    if not match or Path(match[1]).resolve() != library.resolve():
        raise RuntimeError(f"Expected the executable to load {library}\n{loaded}")
    return executable, env, elapsed, int(text_size[1]), digest


def measure(variants):
    workload = None
    results = []
    for pair in range(PAIRS):
        elapsed = [0, 0]
        for variant in (pair % 2, 1 - pair % 2):
            executable, env = variants[variant]
            result = output([executable], text=True, env=env)
            sample = SAMPLE.fullmatch(result.strip())
            if not sample:
                raise RuntimeError(f"Expected a checked lexer sample\n{result}")
            tokens, scans, elapsed[variant] = map(int, sample.groups())
            if min(tokens, scans, elapsed[variant]) <= 0:
                raise RuntimeError(f"Invalid lexer measurement\n{result}")
            if workload is not None and (tokens, scans) != workload:
                raise RuntimeError(f"Workload changed between measurements\n{result}")
            workload = (tokens, scans)
        results.append(elapsed)
    return workload, results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("compiler", type=Path, help="Path to the staged dylan-compiler")
    parser.add_argument("--base", default=DEFAULT_BASE,
                        help="Local Git revision for the old get-token (default %(default)s)")
    args = parser.parse_args()
    target = os.environ.get("OPEN_DYLAN_TARGET_PLATFORM")
    stage_root = os.environ.get("OPEN_DYLAN_USER_ROOT")
    if sys.platform != "linux" or target != "x86_64-linux" or not stage_root:
        parser.error("Set OPEN_DYLAN_TARGET_PLATFORM=x86_64-linux and OPEN_DYLAN_USER_ROOT to Stage 3")

    repo = Path(__file__).resolve().parents[2]
    compiler = args.compiler.resolve(strict=True)
    stage = Path(stage_root).resolve(strict=True)
    revision = output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip()
    base = output(["git", "rev-parse", "--verify", "--end-of-options", f"{args.base}^{{commit}}"],
                  cwd=repo, text=True).strip()
    candidate = (repo / READER / "lexer.dylan").read_bytes()
    previous = get_token(output(["git", "show", f"{base}:{READER.as_posix()}/lexer.dylan"], cwd=repo))
    current = get_token(candidate)
    if previous == current:
        raise RuntimeError("The base and candidate get-token definitions are identical")

    version = output([compiler, "-shortversion"], text=True).strip()
    collector = os.environ.get("CANDIDATE_COLLECTOR", "unrecorded")
    print("### Lexer A/B\n")
    print(f"- Candidate `{revision}`, `get-token` SHA-256 `{sha256(current)}`")
    print(f"- Baseline function from `{base}`, SHA-256 `{sha256(previous)}`")
    print(f"- Compiler `{version}`, executable SHA-256 `{sha256(compiler.read_bytes())}`")
    print(f"- Host {platform.machine()}, {len(os.sched_getaffinity(0))} available logical CPUs, {platform.release()}")
    print(f"- Both variants use `{target}`, `{collector}`, `-build -jobs 1 -back-end llvm` and default tight mode",
          flush=True)

    with tempfile.TemporaryDirectory(prefix="lexer-ab-") as temporary:
        workspace = Path(temporary)
        baseline = candidate.replace(current, previous, 1)
        variants = []
        for label, source in (("baseline", baseline), ("candidate", candidate)):
            executable, env, elapsed, text_size, digest = build_variant(
                compiler, repo, stage, workspace / label, source,
            )
            variants.append((executable, env))
            print(f"- {label} reader build and link {elapsed:.3f} s, `.text` {text_size} bytes, "
                  f"library SHA-256 `{digest}`", flush=True)
        (tokens, scans), results = measure(variants)

    print(f"\nEach process checks {tokens} tokens before timing {scans} scans. Times are elapsed µs.")
    print("\n| Pair | Run order | Baseline | Candidate | Candidate / baseline |")
    print("| --- | --- | ---: | ---: | ---: |")
    ratios = []
    for pair, (old, new) in enumerate(results, 1):
        order = "baseline first" if pair % 2 else "candidate first"
        ratios.append(new / old)
        print(f"| {pair} | {order} | {old} | {new} | {ratios[-1]:.3f} |")
    spread = [f"{min(series)} / {statistics.median(series)} / {max(series)}" for series in zip(*results)]
    print(f"| Min / median / max | | {spread[0]} | {spread[1]} | {statistics.median(ratios):.3f} median |")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f"Lexer comparison failed. {error}") from error
