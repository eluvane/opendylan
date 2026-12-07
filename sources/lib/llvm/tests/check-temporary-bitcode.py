import argparse
import os
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory


DISASSEMBLER_WRAPPER = """#!/bin/sh
if [ -f /dev/stdin ]; then
    : > "$BITCODE_CHECK_READY"
    if [ -n "$BITCODE_CHECK_PEER" ]; then
        tries=0
        until [ -f "$BITCODE_CHECK_PEER" ]; do
            tries=$((tries + 1))
            [ "$tries" -lt 100 ] || exit 24
            sleep 0.1
        done
    fi
    [ "$BITCODE_CHECK_FAIL" != 1 ] || exit 23
fi
exec "$BITCODE_CHECK_DISASSEMBLER" "$@"
"""

SENTINEL = b"existing out.bc\x00\xff\n"


def create_case(root, name, value):
    source_directory = root / name
    source_directory.mkdir()
    (source_directory / f"{name}.ll").write_text(
        f'source_filename = "{name}"\n'
        f'define i32 @{name}() {{\n'
        f'entry:\n  ret i32 {value}\n'
        '}\n',
        encoding="ascii",
    )
    return source_directory


def main():
    parser = argparse.ArgumentParser(description="Check temporary LLVM bitcode on Linux.")
    parser.add_argument("test_application", type=Path)
    application = parser.parse_args().test_application.resolve(strict=True)
    llvm_dis = shutil.which("llvm-dis")
    if llvm_dis is None or shutil.which("llvm-as") is None:
        parser.error("llvm-as and llvm-dis must be on PATH")

    with TemporaryDirectory(prefix="llvm bitcode check ") as directory:
        root = Path(directory)
        work_directory = root / "work"
        tool_directory = root / "bin"
        temp_directory = root / "temp"
        for path in (work_directory, tool_directory, temp_directory):
            path.mkdir()
        sentinel = work_directory / "out.bc"
        sentinel.write_bytes(SENTINEL)

        wrapper = tool_directory / "llvm-dis"
        wrapper.write_text(DISASSEMBLER_WRAPPER, encoding="ascii")
        wrapper.chmod(0o755)
        env = os.environ | {
            "PATH": f"{tool_directory}{os.pathsep}{os.environ['PATH']}",
            "TMPDIR": str(temp_directory),
            "BITCODE_CHECK_DISASSEMBLER": str(Path(llvm_dis).absolute()),
        }

        first = create_case(root, "first", 11)
        second = create_case(root, "second", 22)

        def run_case(tag, source, ready, peer="", *, fail=False):
            marker = root / ready
            result = subprocess.run(
                [str(application), f"--tag={tag}"],
                cwd=work_directory,
                env=env | {
                    "LLVM_TEST": str(source),
                    "BITCODE_CHECK_READY": str(marker),
                    "BITCODE_CHECK_PEER": str(root / peer) if peer else "",
                    "BITCODE_CHECK_FAIL": "1" if fail else "0",
                },
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                timeout=30,
            )
            expected_failed_disassembly = (
                result.returncode != 0 and "llvm-dis exited with status 23" in result.stdout
            )
            passed = expected_failed_disassembly if fail else result.returncode == 0
            if not marker.is_file() or not passed:
                raise RuntimeError(f"{source.name}/{tag} (status {result.returncode}):\n{result.stdout}")

        def check_files():
            if not sentinel.is_file() or sentinel.read_bytes() != SENTINEL:
                raise RuntimeError("The pre-existing out.bc was changed.")
            if leftovers := list(temp_directory.iterdir()):
                raise RuntimeError(f"Temporary bitcode files or directories remain: {leftovers}")

        with ThreadPoolExecutor(max_workers=2) as pool:
            run_first = pool.submit(run_case, "llvm-asm", first, "first-ready", "second-ready")
            run_second = pool.submit(run_case, "llvm-asm", second, "second-ready", "first-ready")
            run_first.result()
            run_second.result()
        check_files()

        run_case("llvm-builder-bitcode", first, "builder-ready")
        check_files()

        run_case("llvm-asm", first, "failure-ready", fail=True)
        check_files()
        print("LLVM bitcode isolation and cleanup checks passed.")


if __name__ == "__main__":
    main()
