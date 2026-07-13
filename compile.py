#!/usr/bin/env python3
"""Compile LimitOrderBook.sol with solc and write build artifacts."""

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

CONTRACT = Path(__file__).with_name("LimitOrderBook.sol")
OUT_DIR = Path(__file__).with_name("out")


def find_solc() -> str:
    solc = shutil.which("solc")
    if solc is None:
        raise SystemExit("solc not found on PATH")
    return solc


def compile_source(solc: str, source: Path, out_dir: Path) -> int:
    out_dir.mkdir(exist_ok=True)
    cmd = [solc, "--bin", "--abi", "--overwrite", "-o", str(out_dir), str(source)]
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        sys.stderr.write(result.stderr)
        return result.returncode
    for line in result.stderr.splitlines():
        if line.strip():
            print(line.strip())
    return 0


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="compile the order book contract")
    parser.add_argument("--check", action="store_true", help="compile without writing artifacts")
    args = parser.parse_args(argv)
    solc = find_solc()
    if args.check:
        result = subprocess.run([solc, "--bin", str(CONTRACT)], capture_output=True, text=True)
        print("syntax ok" if result.returncode == 0 else result.stderr.strip())
        return result.returncode
    code = compile_source(solc, CONTRACT, OUT_DIR)
    if code == 0:
        print(f"wrote artifacts to {OUT_DIR}")
    return code


if __name__ == "__main__":
    raise SystemExit(main())
