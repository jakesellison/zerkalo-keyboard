"""Read-only Installer checks, then inspect and smoke-test the extracted payload."""
from pathlib import Path
import os
import plistlib
import subprocess
import sys
import xml.etree.ElementTree as ET


def check(ok, message):
    if not ok:
        raise SystemExit(message)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


pkg, mode, directory = sys.argv[1:]
base = Path(directory)
home = "CurrentUserHomeDirectory"
check(output("installer", "-dominfo", "-pkg", pkg) == home, "Not a per-user install")
choices = plistlib.loads(subprocess.check_output([
    "installer", "-pkg", pkg, "-target", home, "-showChoicesXML"
]))
choice, = choices[0]["childItems"]
check(choice["choiceIsSelected"] and choice["choiceIsEnabled"], "Missing default choice")
check(len(choice["pathsOfActivePackagesInChoice"]) == 2, "Expected two active components")

subprocess.run(["pkgutil", "--expand-full", pkg, base], check=True)
distribution = ET.parse(base / "Distribution")
check(distribution.find("options").get("hostArchitectures") == "arm64", "Unexpected architecture")
check(distribution.find(".//os-version").get("min") == "26.0", "Unexpected OS minimum")
check({p.name for p in base.iterdir()} == {"Distribution", "Resources", "Zerkalo.pkg", "ZerkaloLab.pkg"},
      "Unexpected package contents")
for resource in ("Welcome.rtf", "Finish.rtf"):
    check((base / "Resources" / resource).read_bytes() == (Path("release/Resources") / resource).read_bytes(),
          "Installer text mismatch")

components = [
    ("Zerkalo", "/Library/Input Methods", "Zerkalo.app", "keyboard"),
    ("ZerkaloLab", "/Applications", "Zerkalo.app", "app"),
]
for exe, location, bundle, src in components:
    component = base / (exe + ".pkg")
    check({p.name for p in component.iterdir()} == {"PackageInfo", "Bom", "Payload"},
          "Unexpected scripts or component files")
    info = ET.parse(component / "PackageInfo").getroot()
    check(info.get("install-location") == location and info.get("relocatable") == "false",
          "Wrong install location")
    payload = component / "Payload"
    app = payload / bundle
    contents = app / "Contents"
    binary = contents / "MacOS" / "Zerkalo"
    expected = {contents / "Info.plist", contents / "_CodeSignature/CodeResources", binary}
    for name in ("engine.js", "words.txt", "Credits.txt", "context.json", "Zerkalo.icns", "ZerkaloTemplate.tiff"):
        path = contents / "Resources" / name
        expected.add(path)
        if name != "ZerkaloTemplate.tiff":
            original = Path("assets" if name.endswith(".icns") else "engine") / name
            check(path.read_bytes() == original.read_bytes(), "Changed resource " + name)
    actual = set()
    for path in payload.rglob("*"):
        check(not path.is_symlink(), "Unexpected symlink")
        if not path.is_dir():
            actual.add(path)
    check(actual == expected, f"Unexpected files in {bundle}: {actual ^ expected}")
    source_info = (Path(src) / "Info.plist").read_bytes()
    check((contents / "Info.plist").read_bytes() == source_info, "Bundle metadata mismatch")
    metadata = plistlib.loads(source_info)
    check(info.get("version") == metadata["CFBundleShortVersionString"], "Wrong version")
    for tag in ("bundle-version", "upgrade-bundle", "strict-identifier"):
        check(info.find(tag + "/bundle").get("id") == metadata["CFBundleIdentifier"], "Missing " + tag)
    check(output("lipo", "-archs", binary) == "arm64", "Wrong binary architecture")
    check("minos 26.0" in output("vtool", "-show-build", binary), "Wrong deployment target")
    for lib in output("otool", "-L", binary).splitlines()[1:]:
        check(lib.strip().startswith(("/usr/lib/", "/System/Library/")), "Non-system dependency " + lib)
    subprocess.run(["codesign", "--verify", "--strict", app], check=True)
    signature = subprocess.check_output(["codesign", "-dv", "--verbose=4", app],
                                        stderr=subprocess.STDOUT, text=True)
    check("runtime" in signature, "Missing hardened runtime")
    if mode == "release":
        check("Authority=Developer ID Application:" in signature and "Timestamp=" in signature
              and "TeamIdentifier=" + os.environ["TEAM_ID"] in signature, "Invalid distribution signature")
    else:
        check("Signature=adhoc" in signature, "Unexpected preview signing identity")
    if exe == "ZerkaloLab":
        check(metadata["CFBundleName"] == metadata["CFBundleDisplayName"] == "Zerkalo", "Wrong name")
        contents = binary.read_bytes()
        check(b"Save completed tests" in contents, "Missing practice history controls")
        check(b"Verified Lab and keyboard navigation" not in contents and
              b"Passed automatic completion" not in contents, "Test harness in Zerkalo")
    if exe == "Zerkalo":
        subprocess.run([binary, "--test"], check=True)
    print(f"Verified ~{location}/{bundle} {info.get('version')}")
print("Both components selected, user home only. No installation performed.")
