#!/usr/bin/env python3
"""Runs the ripplearc_linter rules on the whole app and fails only on new problems.

`flutter analyze` can finish before the custom_lint plugin has sent its results,
so the same commit can pass or fail. This script runs custom_lint directly,
which waits for every result. Problems that were there before this check are in
scripts/ci/custom_lint_baseline.tsv. Every other problem fails the check.

A problem is matched by rule, file and the text of its line, not by its line
number. So old problems stay known when the code around them moves. When the
line itself changes or the file gets a new name, the problem counts as new.
A known problem that is gone fails the check too, until its line is removed from
the baseline. Otherwise the same problem could come back unseen.

Files that git ignores, and other checkouts inside this one, do not count.

The check fails when it cannot trust the result: custom_lint crashes, takes too
long, gives no readable answer, or finds nothing although the baseline has
entries (custom_lint without its plugin entry reports no problem at all).

Usage (from the repository root, after `fvm flutter pub get`):
  python3 scripts/ci/custom_lint_check.py            check
  python3 scripts/ci/custom_lint_check.py --update   write the baseline again
"""
import collections
import json
import os
import re
import signal
import subprocess
import sys

BASELINE = "scripts/ci/custom_lint_baseline.tsv"
OPTIONS = "analysis_options.yaml"
PLUGIN_ENTRY = re.compile(r"^  plugins:\n(?:    - .*\n)*?    - custom_lint\s*$", re.M)
TIMEOUT_SECONDS = int(os.environ.get("CUSTOM_LINT_TIMEOUT_SECONDS", "900"))
HEADER = (
    "# Known ripplearc_linter problems: rule, file, text of the line. Made by\n"
    "# `python3 scripts/ci/custom_lint_check.py --update`. Remove a line when its\n"
    "# problem is corrected. Do not add new problems.\n"
)
NOTHING_FOUND = (
    f"custom_lint found nothing, but {BASELINE} has known problems. The rules probably did not run. "
    "If all of them are corrected, remove their lines by hand."
)


def own_files():
    """The files of this checkout, also new ones, or None outside a git repository."""
    result = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], capture_output=True, text=True)
    return set(result.stdout.split("\0")) if result.returncode == 0 else None


def path_of(diagnostic):
    return os.path.relpath(os.path.realpath(diagnostic["location"]["file"]), os.path.realpath("."))


def stop(message, details=""):
    if details.strip():
        print(details.strip()[-3000:])
    print(f"❌ {message}")
    sys.exit(1)


def options_state():
    state = os.stat(OPTIONS)
    return state.st_ino, state.st_mtime_ns


def run_custom_lint():
    """Returns the diagnostics of the whole app, or stops when they cannot be trusted."""
    before = options_state()
    with open(OPTIONS, encoding="utf-8") as f:
        if not PLUGIN_ENTRY.search(f.read()):
            stop(f"{OPTIONS} has no custom_lint entry under analyzer > plugins. Without it, custom_lint checks nothing.")
    command = ["fvm", "dart", "run", "custom_lint", "--format=json"]
    try:
        # Its own process group, because custom_lint starts more programs.
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, start_new_session=True)
    except FileNotFoundError:
        stop("fvm was not found.")
    try:
        out, err = process.communicate(timeout=TIMEOUT_SECONDS)
    except subprocess.TimeoutExpired:
        stop(f"custom_lint did not finish in {TIMEOUT_SECONDS} seconds.")
    finally:
        # After a timeout or a signal, no program of custom_lint may stay.
        if process.returncode is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
    if options_state() != before:
        stop(f"{OPTIONS} changed while custom_lint ran, for example by scripts/ci/flutter_analyze.sh. Run this check again.")
    start = out.find('{"version"')
    try:
        diagnostics = json.JSONDecoder().raw_decode(out[start:])[0]["diagnostics"] if start >= 0 else None
    except (ValueError, KeyError):
        diagnostics = None
    if diagnostics is None:
        stop(f"custom_lint gave no readable result (exit code {process.returncode}).", out + err)
    if process.returncode != (1 if diagnostics else 0) or re.search(r"(exception|error)s?\b|unhandled", err, re.I):
        stop(f"custom_lint did not end normally (exit code {process.returncode}, {len(diagnostics)} problems).", err)
    files = own_files()
    return [d for d in diagnostics if files is None or path_of(d) in files]


def key_and_place(diagnostic):
    path = path_of(diagnostic)
    number = diagnostic["location"]["range"]["start"]["line"]
    with open(path, encoding="utf-8") as f:
        text = " ".join(f.read().split("\n")[number - 1].split())
    return (diagnostic["code"], path, text), f"{path}:{number}"


def read_baseline():
    if not os.path.exists(BASELINE):
        stop(f"{BASELINE} is missing.")
    with open(BASELINE, encoding="utf-8") as f:
        lines = [line.rstrip("\n") for line in f if line.strip() and not line.startswith("#")]
    entries = [tuple(line.split("\t", 2)) for line in lines]
    if any(len(entry) != 3 for entry in entries):
        stop(f"{BASELINE} needs three parts in each line: rule, file, text.")
    return collections.Counter(entries)


def main(arguments):
    if arguments not in ([], ["--update"]):
        print(__doc__)
        sys.exit(2)
    # Python ends at once on these signals and would leave custom_lint running.
    for number in (signal.SIGTERM, signal.SIGHUP):
        if signal.getsignal(number) != signal.SIG_IGN:  # nohup ignores SIGHUP.
            signal.signal(number, lambda received, _: sys.exit(128 + received))
    if arguments:
        found = sorted(key_and_place(d)[0] for d in run_custom_lint())
        if not found and os.path.exists(BASELINE) and read_baseline():
            stop(NOTHING_FOUND)
        with open(BASELINE, "w", encoding="utf-8") as f:
            f.write(HEADER + "".join("\t".join(key) + "\n" for key in found))
        print(f"{BASELINE} has {len(found)} known problems now. Read the change before you commit it.")
        return

    known = read_baseline()
    print("🔍 Running the ripplearc_linter rules on the whole app...")
    diagnostics = run_custom_lint()
    if known and not diagnostics:
        stop(NOTHING_FOUND)
    left = collections.Counter(known)
    new = []
    for diagnostic in diagnostics:
        key, place = key_and_place(diagnostic)
        if left[key] > 0:
            left[key] -= 1
        else:
            new.append(f"{place} • {key[0]} • {diagnostic['problemMessage']} {diagnostic.get('correctionMessage') or ''}".rstrip())
    gone = sorted(left.elements())
    if gone:
        print(f"{len(gone)} known problems are gone. Remove these lines from {BASELINE}:")
        print("\n".join(f"  {rule} • {path} • {text}" for rule, path, text in gone))
    if new:
        print("\n".join(sorted(new)))
        stop(f"{len(new)} new problems. Correct them. Known problems from before: {len(diagnostics) - len(new)}.")
    if gone:
        stop(f"No new problems, but {len(gone)} lines of the baseline are not needed any more. Remove them, so that these problems cannot come back unseen.")
    print(f"✅ No new problems. Known problems from before: {len(diagnostics)}.")


if __name__ == "__main__":
    main(sys.argv[1:])
