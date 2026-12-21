"""Check the distributed 0.26.0 ZIP offline, without extracting or executing it."""

import argparse
import hashlib
from pathlib import Path
import subprocess
import zipfile


ROOT = Path(__file__).resolve().parents[1]
SHA256 = "ba0a914c110ad88472502f09850fdbed3c4c542077247f1b964934acd3bd032e"


def verify(path):
    with path.open("rb") as stream:
        digest = hashlib.sha256()
        for block in iter(lambda: stream.read(65536), b""):
            digest.update(block)
    if digest.hexdigest() != SHA256:
        raise SystemExit("Checksum mismatch. Expected the original 0.26.0 ZIP.")

    with zipfile.ZipFile(path) as archive:
        for name in ("engine.js", "words.txt", "Credits.txt"):
            original = subprocess.check_output(
                ["git", "show", "v0.26.0:build/" + name], cwd=ROOT
            )
            for bundle in ("Zerkalo.app", "Zerkalo.app/Contents/Helpers/Zerkalo.app"):
                resource = f"{bundle}/Contents/Resources/{name}"
                if archive.read(resource) != original:
                    raise SystemExit(f"Resource differs from the source tag: {resource}")
    print("0.26.0 checksum and all six bundled resources match.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    verify(parser.parse_args().archive)
