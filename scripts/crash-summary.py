#!/usr/bin/env python3
"""Prints what matters of the crash reports of Lacuna, because the log of a run on GitHub is often all there is to read.

    python3 scripts/crash-summary.py [folder]     default: ~/Library/Logs/DiagnosticReports
"""
import glob
import json
import os
import sys


def summary(text, most=45):
    """A report is one line of JSON about the file and then one JSON object with everything else."""
    report = json.loads(text.split("\n", 1)[1])
    images = report.get("usedImages", [])
    out = [f"{report.get('captureTime')} {report.get('procName')}, open since {report.get('procLaunch')}"]
    out += [f"{key}: {json.dumps(report[key])[:600]}" for key in ("exception", "termination", "asi") if report.get(key)]
    threads = [("last exception", report["lastExceptionBacktrace"])] if report.get("lastExceptionBacktrace") else []
    threads += [(f"thread {i}", t.get("frames", [])) for i, t in enumerate(report.get("threads", [])) if t.get("triggered")]
    for name, frames in threads:
        out.append(name)
        for frame in frames[:most]:
            index = frame.get("imageIndex", -1)
            image = images[index].get("name", "?") if 0 <= index < len(images) else "?"
            place = f" {frame['sourceFile']}:{frame.get('sourceLine')}" if frame.get("sourceFile") else ""
            out.append(f"  {image}  {frame.get('symbol', hex(frame.get('imageOffset', 0)))}{place}"[:260])
    return out


def main():
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/Library/Logs/DiagnosticReports")
    for path in sorted(glob.glob(os.path.join(folder, "Lacuna*.ips"))):
        try:
            with open(path, encoding="utf-8") as f:
                lines = summary(f.read())
        except (ValueError, IndexError, KeyError, TypeError) as problem:
            lines = [f"{os.path.basename(path)} cannot be read: {problem}"]
        for line in lines:
            print("CRASH", line)


if __name__ == "__main__":
    main()
