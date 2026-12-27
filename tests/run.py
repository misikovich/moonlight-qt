"""Build and run the same client checks locally and on GitHub-hosted runners."""
import argparse
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build" / "tests"
REPORT = BUILD / "report"
SYSTEM = platform.system()
EVIDENCE = ("results.xml", "home.png", "preferences.png", "menu.png", "settings.png")


def build(jobs):
    BUILD.mkdir(parents=True, exist_ok=True)
    qmake = shutil.which("qmake6") or "qmake"
    subprocess.run([qmake, "-r", str(ROOT / "moonlight-qt.pro"), "CONFIG+=ci-tests"],
                   cwd=BUILD, check=True)
    make = "jom" if SYSTEM == "Windows" else "make"
    subprocess.run([make, f"-j{jobs}", "release"], cwd=BUILD, check=True)


def run():
    binary = BUILD / "app" / {
        "Linux": "moonlight",
        "Windows": "release/Moonlight.exe",
        "Darwin": "Moonlight.app/Contents/MacOS/Moonlight",
    }[SYSTEM]
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               SDL_VIDEODRIVER="dummy", SDL_AUDIODRIVER="dummy")
    if SYSTEM == "Windows":
        libs = ROOT / "libs/windows/lib/x64"
        hook = BUILD / "AntiHooking/release"
        env["PATH"] = os.pathsep.join([str(libs), str(hook), env["PATH"]])
    with tempfile.TemporaryDirectory() as tmp:
        # Only export named evidence. Portable settings contain client credentials.
        work = Path(tmp)
        (work / "portable.dat").touch()
        try:
            with (REPORT / "client.log").open("wb") as log:
                subprocess.run([str(binary)], cwd=work, env=env, check=True,
                               stdout=log, stderr=subprocess.STDOUT, timeout=90)
        finally:
            for name in EVIDENCE:
                if (work / name).is_file():
                    shutil.copyfile(work / name, REPORT / name)
            print((REPORT / "client.log").read_text(errors="replace"))
    suite = ET.parse(REPORT / "results.xml")
    if not suite.findall(".//testcase") or any(suite.findall(".//" + tag)
                                              for tag in ("failure", "error", "skipped")):
        raise SystemExit("Missing, skipped or failed client tests")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-j", type=int, default=min(os.cpu_count() or 2, 8))
    parser.add_argument("--no-build", action="store_true")
    args = parser.parse_args()
    REPORT.mkdir(parents=True, exist_ok=True)
    for name in (*EVIDENCE, "client.log"):
        (REPORT / name).unlink(missing_ok=True)
    if not args.no_build:
        build(args.j)
    run()
