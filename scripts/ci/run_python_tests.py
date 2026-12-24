#!/usr/bin/env python3
"""Run every Python test in the repository, so none can be left out of CI unnoticed.

Tests are found by name (test_*.py), each file runs in its own process, and a
file that runs no tests is a failure.
"""

import concurrent.futures
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
TIMEOUT = 180


def test_files():
    listed = subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard",
         "test_*.py", "**/test_*.py"],
        cwd=ROOT, check=True, capture_output=True, text=True)
    return sorted(set(listed.stdout.splitlines()))


def problem(returncode, output):
    """Why a finished test file counts as failed, or None when it passed."""
    if returncode != 0:
        return f"exit status {returncode}"
    ran = re.search(r"^Ran (\d+) tests?", output, re.MULTILINE)
    if not ran or int(ran.group(1)) == 0:
        return "ran no tests"
    return None


def run(name):
    try:
        done = subprocess.run(
            [sys.executable, str(ROOT / name)], cwd=ROOT, timeout=TIMEOUT,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    except subprocess.TimeoutExpired:
        return name, f"no result in {TIMEOUT} seconds", ""
    return name, problem(done.returncode, done.stdout), done.stdout


def main():
    names = test_files()
    if not names:
        print("No Python tests found")
        return 1
    failed = 0
    with concurrent.futures.ThreadPoolExecutor() as pool:
        for name, why, output in pool.map(run, names):
            summary = [line for line in output.splitlines() if line.strip()][-1:] or [""]
            print(f"{'FAIL' if why else 'ok  '} {name}: {why or summary[0]}")
            if why:
                failed += 1
                print(output)
    print(f"{len(names) - failed} of {len(names)} test files passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
