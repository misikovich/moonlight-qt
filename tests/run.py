"""Build and run the same client checks locally and on GitHub-hosted runners."""
import argparse
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build" / "tests"
REPORT = BUILD / "report"
SYSTEM = platform.system()
PREFERENCES = Path.home() / "Library/Preferences/com.moonlight-stream.Moonlight.plist"

# Without a language, the results depend on the one of this machine
SETTINGS = """[General]
language=1
detectnetblocking=false
mdns=false
"""

# One paired PC with a CA-trusted identity, for which no certificate is stored
SAVED_PC = SETTINGS + r"""
[hosts]
size=1
1\hostname=Saved PC
1\uuid=ca-saved-pc
1\serverid=ca-saved-pc
1\manualaddress=127.0.0.1
1\manualport=9
1\apps\size=3
1\apps\1\name=Game A
1\apps\1\id=1
1\apps\2\name=Game B
1\apps\2\id=2
1\apps\3\name=Game C
1\apps\3\id=3
"""

# Fails unless connections to this machine work and all others are refused right away.
# 192.0.2.1 is reserved for documentation, so nothing ever answers there.
PROBE = """
import socket
server = socket.create_server(("127.0.0.1", 0))
socket.create_connection(server.getsockname(), 5).close()
for kind in (socket.SOCK_STREAM, socket.SOCK_DGRAM):
    with socket.socket(socket.AF_INET, kind) as client:
        client.settimeout(2)
        try:
            client.connect(("192.0.2.1", 47989))
            client.send(b"test")
        except TimeoutError:
            raise SystemExit("not blocked")
        except OSError:
            continue
        raise SystemExit("not blocked")
"""

# Settings of the portable profile, and the pictures to keep
SUITES = {
    "client": (SETTINGS, ("home.png", "preferences.png", "menu.png", "settings.png")),
    "regressions": (SAVED_PC, ()),
}


def build(jobs):
    BUILD.mkdir(parents=True, exist_ok=True)
    qmake = shutil.which("qmake6") or "qmake"
    subprocess.run([qmake, "-r", str(ROOT / "moonlight-qt.pro"), "CONFIG+=ci-tests"],
                   cwd=BUILD, check=True)
    make = "jom" if SYSTEM == "Windows" else "make"
    subprocess.run([make, f"-j{jobs}", "release"], cwd=BUILD, check=True)


def sandbox():
    """Command prefix that keeps the client away from real hosts and settings, if there is one."""
    if SYSTEM == "Darwin":
        prefix = ["sandbox-exec", "-p", f"""(version 1)(allow default)
            (deny network-outbound (remote ip))
            (allow network-outbound (remote ip "localhost:*"))
            (deny file-write* (literal "{PREFERENCES}"))"""]
    elif SYSTEM == "Linux":
        prefix = ["unshare", "-rn", "sh", "-c", 'ip link set lo up && exec "$@"', "sh"]
    else:
        return []
    try:
        subprocess.run([*prefix, sys.executable, "-c", PROBE], check=True, capture_output=True, timeout=30)
        return prefix
    except (OSError, subprocess.SubprocessError):
        return []


def run(suite, prefix):
    settings, pictures = SUITES[suite]
    report = REPORT / suite
    report.mkdir(parents=True)
    binary = BUILD / "app" / {
        "Linux": "moonlight",
        "Windows": "release/Moonlight.exe",
        "Darwin": "Moonlight.app/Contents/MacOS/Moonlight",
    }[SYSTEM]
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               SDL_VIDEODRIVER="dummy", SDL_AUDIODRIVER="dummy", MOONLIGHT_TEST_SUITE=suite)
    if SYSTEM == "Windows":
        libs = ROOT / "libs/windows/lib/x64"
        hook = BUILD / "AntiHooking/release"
        env["PATH"] = os.pathsep.join([str(libs), str(hook), env["PATH"]])
    problem = None
    with tempfile.TemporaryDirectory() as tmp:
        # Only export named evidence. Portable settings contain client credentials.
        work = Path(tmp)
        (work / "portable.dat").touch()
        # QSettings names the folder after the domain on macOS
        profile = work / ("moonlight-stream.com" if SYSTEM == "Darwin" else "Moonlight Game Streaming Project")
        profile.mkdir()
        (profile / "Moonlight.ini").write_text(settings)
        with (report / "client.log").open("wb") as log:
            try:
                subprocess.run([*prefix, str(binary)], cwd=work, env=env, check=True,
                               stdout=log, stderr=subprocess.STDOUT, timeout=90)
            except subprocess.TimeoutExpired:
                problem = "timed out"
            except subprocess.CalledProcessError as error:
                problem = f"exited with {error.returncode}"
        for name in ("results.xml", *pictures):
            if (work / name).is_file():
                shutil.copyfile(work / name, report / name)
    print((report / "client.log").read_text(errors="replace"))
    try:
        results = ET.parse(report / "results.xml")
    except (OSError, ET.ParseError):
        return problem or "wrote no results"
    if not results.findall(".//testcase") or any(results.findall(".//" + tag)
                                                for tag in ("failure", "error", "skipped")):
        return "has missing, skipped or failed tests"
    return problem


def untranslated():
    """Texts of the interface that have no Norwegian translation."""
    known = set()
    for name in ("console_nb_NO.ts", "qml_nb_NO.ts"):
        for context in ET.parse(ROOT / "app/languages" / name).getroot().iter("context"):
            for message in context.iter("message"):
                translation = message.find("translation")
                if translation is not None and translation.get("type") is None and \
                        "".join(translation.itertext()).strip():
                    known.add((context.findtext("name"), message.findtext("source")))
    literal = r'"(?:[^"\\]|\\.)*"'
    text = rf"({literal}(?:\s*\+\s*{literal})*)"
    missing = []

    def check(path, context, source):
        source = "".join(part[1:-1] for part in re.findall(literal, source))
        source = source.replace(r"\n", "\n").replace(r"\"", '"')
        if (context, source) not in known:
            missing.append(f"{path.relative_to(ROOT)}: {source}")

    for path in sorted((ROOT / "app/gui").rglob("*.qml")):
        code = path.read_text(encoding="utf-8")
        for match in re.finditer(rf"\bqsTr\(\s*{text}", code):
            check(path, path.stem, match[1])
        for match in re.finditer(rf'\bqsTranslate\(\s*"(\w+)"\s*,\s*{text}', code):
            check(path, match[1], match[2])
    path = ROOT / "app/streaming/streammenu.cpp"
    for match in re.finditer(rf"\btr\(\s*{text}", path.read_text(encoding="utf-8")):
        check(path, "StreamMenu", match[1])
    return missing


def wrong_signatures():
    """Run generate-dmg.sh with stand-ins for the build tools, and check who would sign the disk image.
    create-dmg uses any certificate in the keychain, which names its owner, unless it is told not to."""
    if SYSTEM == "Windows":
        return []
    stubs = {
        "create-dmg": 'printf "%s\\n" "$@" > create-dmg.txt; touch "$2/Moonlight.dmg"',
        "dsymutil": 'mkdir "$3"',
        "lipo": "echo arm64",
        "sysctl": "echo 1",
        **dict.fromkeys(("codesign", "git", "macdeployqt", "make", "python3", "qmake", "xcrun"), ":"),
    }
    problems = []
    for identity, expected in (("", "--no-code-sign"), ("Test", "--identity=Test")):
        with tempfile.TemporaryDirectory() as tmp:
            work = Path(tmp)
            (work / "bin").mkdir()
            for name, script in stubs.items():
                (work / "bin" / name).write_text(f"#!/bin/sh\n{script}\n")
                (work / "bin" / name).chmod(0o755)
            env = dict(os.environ, PATH=f"{work / 'bin'}{os.pathsep}{os.environ['PATH']}", CI_VERSION="0",
                       SIGNING_IDENTITY=identity, SIGNING_PROVIDER_SHORTNAME="", NOTARY_KEYCHAIN_PROFILE="")
            result = subprocess.run(["bash", str(ROOT / "scripts/generate-dmg.sh"), "Release", "arm64", "--deps-ready"],
                                    cwd=work, env=env, capture_output=True, text=True, timeout=30)
            arguments = work / "create-dmg.txt"
            if result.returncode or not arguments.is_file():
                problems.append(f"generate-dmg.sh failed: {result.stderr.strip()}")
            elif expected not in arguments.read_text().splitlines():
                problems.append(f"With SIGNING_IDENTITY={identity!r}, create-dmg didn't get {expected}")
    return problems


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-j", type=int, default=min(os.cpu_count() or 2, 8))
    parser.add_argument("--no-build", action="store_true")
    parser.add_argument("--require-sandbox", action="store_true",
                        help="fail if the client can't be kept away from the network")
    args = parser.parse_args()
    shutil.rmtree(REPORT, ignore_errors=True)
    REPORT.mkdir(parents=True)
    if not args.no_build:
        build(args.j)

    prefix = sandbox()
    if args.require_sandbox and not prefix:
        raise SystemExit("Can't block the network for the tests on this machine")
    print("Network:", "only this machine" if prefix else "NOT blocked, no sandbox available", flush=True)

    problems = [f"{suite} {problem}" for suite in SUITES if (problem := run(suite, prefix))]
    missing = untranslated()
    (REPORT / "translations.txt").write_text("\n".join(missing), encoding="utf-8")
    if missing:
        problems.append("Norwegian translations are missing:\n  " + "\n  ".join(missing))
    signatures = wrong_signatures()
    (REPORT / "signatures.txt").write_text("\n".join(signatures), encoding="utf-8")
    problems += signatures
    if problems:
        raise SystemExit("FAILED: " + "\n".join(problems))
    print("All tests passed")
