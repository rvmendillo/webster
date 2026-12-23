#!/usr/bin/env python3
"""Fails unless tests run every line and function of LacunaKit (constitution II).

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
    lines = done = functions = called = 0
    bad = []
    for f in sorted(files, key=lambda x: x["filename"]):
        s = f["summary"]
        lines += s["lines"]["count"]
        done += s["lines"]["covered"]
        functions += s["functions"]["count"]
        called += s["functions"]["covered"]
        if s["lines"]["covered"] < s["lines"]["count"] or s["functions"]["covered"] < s["functions"]["count"]:
            bad.append((os.path.relpath(f["filename"], sources), s, missed_lines(f["segments"])))
    # a file that no test loads would be missing from the report, not reported as untested
    on_disk = {os.path.join(d, x) for d, _, names in os.walk(sources) for x in names if x.endswith(".swift")}
    silent = sorted(os.path.relpath(p, sources) for p in on_disk - {os.path.abspath(f["filename"]) for f in files} if has_code(p))
    print(f"LacunaKit: {done} of {lines} lines, {called} of {functions} functions, {len(files)} files")
    for name, s, missed in bad:
        print(f"  {name}: {s['lines']['covered']} of {s['lines']['count']} lines, {s['functions']['covered']} of {s['functions']['count']} functions; not run: {missed[:40]}")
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
