"""Check a Zerkalo release ZIP offline, without extracting or executing it."""

import argparse
import hashlib
from pathlib import Path
import subprocess
import zipfile


ROOT = Path(__file__).resolve().parents[1]
RELEASES = {
    "f7e2849b8984a005dffbcc9db8b080f50ee97cef31c82cf152f81d7b45ec34c7": ("0.28.25", "engine"),
    "5443fb7da2d893832f9908dae4f6dccd151476ead5331a19c9aba0dbccc81fb8": ("0.26.0", "build"),
    "347de6d0419bbfa94cc0c60528dafaa35ef8b29c57336958d835a4dca27c288a": ("0.27.0", "engine"),
}


def verify(path):
    with path.open("rb") as stream:
        digest = hashlib.sha256()
        for block in iter(lambda: stream.read(65536), b""):
            digest.update(block)
    release = RELEASES.get(digest.hexdigest())
    if not release:
        raise SystemExit("Checksum mismatch. Expected a supported notarized ZIP.")
    version, folder = release
    names = ["engine.js", "words.txt", "Credits.txt"]
    if folder == "engine":
        names.append("context.json")
    with zipfile.ZipFile(path) as archive:
        for name in names:
            original = subprocess.check_output(
                ["git", "show", f"v{version}:{folder}/{name}"], cwd=ROOT
            )
            for bundle in ("Zerkalo.app", "Zerkalo.app/Contents/Helpers/Zerkalo.app"):
                resource = f"{bundle}/Contents/Resources/{name}"
                if archive.read(resource) != original:
                    raise SystemExit(f"Resource differs from the source tag: {resource}")
    print(f"{version} checksum and all {len(names) * 2} bundled resources match.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    verify(parser.parse_args().archive)
