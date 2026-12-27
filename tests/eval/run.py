"""Put bugs that Moonlight had before back, one at a time, and check that the tests notice.

A bug only counts as caught if the test that is meant for it fails, for the expected reason. All work happens in a
copy below build/eval, so the checkout is never changed.
"""
import argparse
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
EVAL = ROOT / "build" / "eval"
COPY = EVAL / "src"
REPORT = COPY / "build" / "tests" / "report"
# The suite that existed before this evaluation, to show what the other one adds
OLD_SUITE = "client"


def sync():
    """Copy the checkout with its uncommitted changes. Unchanged files keep their times."""
    def listed(*options):
        output = subprocess.run(["git", "ls-files", "-z", *options], cwd=ROOT, check=True, capture_output=True).stdout
        return [Path(os.fsdecode(name)) for name in output.split(b"\0") if name]

    files = {path for path in listed("--recurse-submodules") + listed("--others", "--exclude-standard")
             if (ROOT / path).is_file()}
    if COPY.exists():
        for path in [path for path in COPY.rglob("*") if path.is_file() or path.is_symlink()]:
            relative = path.relative_to(COPY)
            if relative.parts[0] not in ("build", "libs") and relative not in files:
                path.unlink()
    for path in files:
        target = COPY / path
        if not target.is_file() or target.read_bytes() != (ROOT / path).read_bytes():
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / path, target)
    libs = COPY / "libs"
    if (ROOT / "libs").is_dir() and not libs.exists():
        libs.symlink_to(ROOT / "libs", target_is_directory=True)


def test(name, jobs, no_build=False):
    """Returns what each failed test of each suite printed, or None if there are no results."""
    log = EVAL / "logs" / f"{name}.log"
    log.parent.mkdir(parents=True, exist_ok=True)
    shutil.rmtree(REPORT, ignore_errors=True)
    command = [sys.executable, "tests/run.py", f"-j{jobs}"] + (["--no-build"] if no_build else [])
    with log.open("wb") as output:
        status = subprocess.run(command, cwd=COPY, stdout=output, stderr=subprocess.STDOUT, timeout=3600).returncode
    failed = {}
    for suite in REPORT.glob("*/"):
        # Unlike the XML, the log is there after a crash as well
        text = (suite / "client.log").read_text(encoding="utf-8", errors="replace")
        failed[suite.name] = {match[1]: match[2].strip() for match in
                              re.finditer(r"^FAIL!  : \w+::(\w+)\((.*(?:\n   .*)*)", text, re.MULTILINE)}
        if not (suite / "results.xml").is_file():
            failed[suite.name]["(crashed or timed out)"] = ""
    for name in ("translations", "signatures"):
        if not (REPORT / f"{name}.txt").is_file():
            return status, None  # It didn't build
        problems = (REPORT / f"{name}.txt").read_text(encoding="utf-8")
        failed[name] = {name: problems} if problems else {}
    return status, failed


def apply(patch):
    """Returns the original contents of the files that it changes, or None if it doesn't apply.
    The contents are None for files that it creates."""
    text = patch.read_text(encoding="utf-8")
    files = {COPY / name for name in re.findall(r"^(?:--- a|\+\+\+ b)/(\S+)", text, re.MULTILINE)}
    before = {path: path.read_bytes() if path.is_file() else None for path in files}
    # Inside of a repository, git would skip files of an ignored directory without an error
    env = dict(os.environ, GIT_CEILING_DIRECTORIES=str(COPY.parent))
    applied = subprocess.run(["git", "apply", str(patch)], cwd=COPY, env=env, capture_output=True)
    if applied.returncode or not before or any(
            (path.read_bytes() if path.is_file() else None) == old for path, old in before.items()):
        restore(before)
        return None
    return before


def restore(before):
    for path, contents in before.items():
        if contents is None:
            path.unlink(missing_ok=True)
        else:
            path.write_bytes(contents)


def evaluate(case, jobs):
    before = apply(HERE / "bugs" / f"{case['id']}.patch")
    if before is None:
        return {"result": "stale", "note": "the patch doesn't apply anymore"}
    try:
        _, failed = test(case["id"], jobs)
    finally:
        restore(before)
    if failed is None:
        return {"result": "stale", "note": "it doesn't build anymore"}
    messages = {name: message for tests in failed.values() for name, message in tests.items()}
    result = {"result": "missed", "before": bool(failed.get(OLD_SUITE)), "failed": messages}
    if case["test"] in messages:
        # A broken patch can make the right test fail as well
        if case["because"] in messages[case["test"]]:
            result["result"] = "caught"
        else:
            result["note"] = f"{case['test']} failed for another reason: {messages[case['test']]}"
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("cases", nargs="*", help="only these bugs")
    parser.add_argument("-j", type=int, default=min(os.cpu_count() or 2, 8))
    parser.add_argument("--repeat", type=int, default=1, help="how often the unchanged code has to pass first")
    args = parser.parse_args()

    catalogue = json.loads((HERE / "cases.json").read_text(encoding="utf-8"))
    known = {case["id"]: case for case in catalogue["cases"]}
    if unknown := set(args.cases) - set(known):
        parser.error("unknown bugs: " + ", ".join(sorted(unknown)))
    system = platform.system()
    cases = [case for case in catalogue["cases"] if not args.cases or case["id"] in args.cases]
    skipped = [case["id"] for case in cases if system not in case.get("platforms", [system])]
    cases = [case for case in cases if case["id"] not in skipped]

    sync()
    print("Testing the unchanged code", flush=True)
    for attempt in range(args.repeat):
        status, failed = test(f"unchanged-{attempt + 1}", args.j, no_build=attempt > 0)
        if status:
            raise SystemExit(f"The unchanged code fails, so nothing can be measured: {failed}\n"
                             f"See {EVAL / 'logs' / f'unchanged-{attempt + 1}.log'}")

    results = {}
    for case in cases:
        start = time.monotonic()
        results[case["id"]] = result = evaluate(case, args.j)
        result["seconds"] = round(time.monotonic() - start)
        others = [name for name in result.get("failed", {}) if name != case["test"]]
        note = result.get("note") or (f"other failures: {', '.join(others)}" if others else "")
        print(f"{result['result']:8}{case['id']:32}{note}", flush=True)

    caught = sum(result["result"] == "caught" for result in results.values())
    before = sum(result.get("before", False) for result in results.values())
    summary = {"system": system, "caught": caught, "cases": len(cases), "caught_by_old_suite": before,
               "not_on_this_system": skipped, "gaps": len(catalogue["gaps"]), "results": results}
    (EVAL / "results.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")

    print(f"\nCaught {caught} of {len(cases)} bugs. The {OLD_SUITE} suite alone notices {before}.")
    if skipped:
        print(f"Not on {system}: {', '.join(skipped)}")
    print(f"{len(catalogue['gaps'])} more known bugs have no test, see tests/eval/cases.json.")
    return caught != len(cases)


if __name__ == "__main__":
    sys.exit(main())
