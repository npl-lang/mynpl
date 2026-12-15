#!/usr/bin/env python3
"""Enforce maximum source-file line count (default: 800 lines).

Usage:
  python3 tools/check_line_limit.py                     # check all lib/ and examples/
  python3 tools/check_line_limit.py --max-lines 800 <paths...>
"""

import argparse
import os
import sys
from pathlib import Path

SOURCE_EXTS = {".scm", ".sld", ".c", ".h", ".m", ".wgsl"}
SKIP_DIRS = {".git", ".cache", "build", "node_modules", "__pycache__"}


def iter_files(roots):
    for root in roots:
        p = Path(root)
        if p.is_file():
            yield p
        elif p.is_dir():
            for dirpath, dirnames, filenames in os.walk(p):
                dirnames[:] = [d for d in sorted(dirnames) if d not in SKIP_DIRS]
                for fn in sorted(filenames):
                    fp = Path(dirpath) / fn
                    if fp.suffix in SOURCE_EXTS:
                        yield fp


def main():
    parser = argparse.ArgumentParser(description="Check source file line count limits.")
    parser.add_argument("--max-lines", type=int, default=800,
                        help="Maximum allowed lines per file (default: 800)")
    parser.add_argument("paths", nargs="*", default=["lib", "examples"],
                        help="Files or directories to check (default: lib examples)")
    args = parser.parse_args()

    violations = []
    checked = 0
    for fp in iter_files(args.paths):
        checked += 1
        with fp.open("r", encoding="utf-8", errors="replace") as f:
            n = sum(1 for _ in f)
        if n > args.max_lines:
            violations.append((n, str(fp)))

    if violations:
        violations.sort(reverse=True)
        print(f"FAIL: {len(violations)} file(s) exceed the {args.max_lines}-line limit:")
        for n, path in violations:
            print(f"  {n:5d} lines  {path}")
        return 1

    print(f"OK: {checked} file(s) checked, all <= {args.max_lines} lines.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
