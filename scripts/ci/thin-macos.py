"""Keep only the requested architecture in the deployed app, never in the SDK."""
from pathlib import Path
import subprocess
import sys


def thin(app, target):
    # macOS 64-bit little-endian Mach-O, FAT_MAGIC and FAT_MAGIC_64.
    magic = {bytes.fromhex(h) for h in ("cffaedfe", "cafebabe", "cafebabf")}
    for path in app.rglob("*"):
        if path.is_symlink() or not path.is_file():
            continue
        with path.open("rb") as stream:
            if stream.read(4) not in magic:
                continue

        archs = subprocess.check_output(["lipo", "-archs", path], text=True).split()
        if target not in archs:
            sys.exit(f"{path} lacks {target} (found {archs})")
        if len(archs) > 1:
            subprocess.run(["lipo", path, "-thin", target, "-output", path], check=True)


if __name__ == "__main__":
    thin(Path(sys.argv[1]), sys.argv[2])
