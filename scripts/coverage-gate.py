#!/usr/bin/env python3
"""Fails unless tests run every line and function of LacunaKit (constitution II).

The compiler makes a function of its own of every value after "??". Many of those cannot occur, such as the fallback for a
column that is never empty. They are counted and printed, but only lines and written functions decide.

    swift test --package-path ios/LacunaKit --enable-code-coverage
    python3 scripts/coverage-gate.py [coverage.json]
"""
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKAGE = os.path.join(ROOT, "ios", "LacunaKit")


def missed_lines(segments):
    """Line numbers that hold code no test ran. A segment is [line, column, count, has count, starts a region, is a gap]."""
    missed, ran = set(), set()
    for this, after in zip(segments, segments[1:]):
        line, _, count, counted, _, gap = this[:6]
        if not counted or gap:
            continue
        lines = range(line, after[0] + (1 if after[1] > 1 else 0))
        (ran if count else missed).update(lines)
    return sorted(missed - ran)


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else subprocess.run(
        [os.environ.get("SWIFT", "swift"), "test", "--package-path", PACKAGE, "--show-codecov-path"], capture_output=True, text=True, check=True).stdout.strip()
    with open(path, encoding="utf-8") as f:
        data = json.load(f)["data"][0]
    sources = os.path.join(PACKAGE, "Sources", "LacunaKit") + os.sep
    files = [f for f in data["files"] if os.path.abspath(f["filename"]).startswith(sources)]
    count = {}  # (file, line, column) of a function: how often it ran, in any of its versions
    fallback = set()
    for f in data["functions"]:
        name = os.path.abspath(f["filenames"][0])
        if name.startswith(sources):
            place = (name, *f["regions"][0][:2])
            count[place] = max(count.get(place, 0), f["count"])
            if "fu" in f["name"] and "fU" not in f["name"].rsplit("fu", 1)[-1]:
                fallback.add(place)  # an implicit closure
    written = {p: n for p, n in count.items() if p not in fallback}
    total = sum(f["summary"]["lines"]["count"] for f in files)
    missed = {f["filename"]: missed_lines(f["segments"]) for f in files}
    silent_functions = sorted(p for p, n in written.items() if not n)
    bad = [name for name in missed if missed[name]] + silent_functions
    # a file that no test loads would be missing from the report, not reported as untested
    on_disk = {os.path.join(d, x) for d, _, names in os.walk(sources) for x in names if x.endswith(".swift")}
    silent = sorted(os.path.relpath(p, sources) for p in on_disk - {os.path.abspath(f["filename"]) for f in files} if has_code(p))
    print(f"LacunaKit: {total - sum(map(len, missed.values()))} of {total} lines, {len(written) - len(silent_functions)} of {len(written)} functions, {len(files)} files")
    print(f"  fallbacks after ?? that never occurred: {sum(not count[p] for p in fallback)} of {len(fallback)}")
    for name in sorted(missed):
        if missed[name]:
            print(f"  {os.path.relpath(name, sources)}: lines not run: {missed[name][:40]}")
    for name, line, column in silent_functions:
        print(f"  {os.path.relpath(name, sources)}:{line}:{column}: function not run")
    for name in silent:
        print(f"  {name}: not in the report")
    if not files or bad or silent:
        sys.exit("Coverage is below 100%.")


def has_code(path):
    """Files that only declare protocols or stored constants are not in the report."""
    with open(path, encoding="utf-8") as f:
        return any(word in f.read() for word in ("func ", "init(", "{ get", "var body"))


if __name__ == "__main__":
    main()
