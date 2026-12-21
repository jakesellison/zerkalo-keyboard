#!/bin/zsh
# Run from the repository on an Apple silicon Mac signed into Red Ducks in Xcode.
set -euo pipefail
cd "${0:a:h:h}"
out="$PWD/build/cloud-$(plutil -extract CFBundleShortVersionString raw app/Info.plist)"
archive="$out/Zerkalo.xcarchive"
app="Zerkalo.app"
bundle="$archive/Products/Applications/$app"
team=2PQ2SZ2X59
case "${1:-}" in
prepare)
    mkdir -p "$out"
    [[ ! -e "$archive" ]] || { echo 'Archive already exists. Move the previous archive before starting a new build.'; exit 1; }
    mkdir -p "$archive/Products/Applications"
    ditto "build/Applications/$app" "$bundle"
    keyboard="$bundle/Contents/Helpers/Zerkalo.app"
    mkdir -p "$bundle/Contents/Helpers"
    ditto build/Zerkalo.app "$keyboard"
    dev=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development:/ && !found {print $2;found=1}')
    [[ -n "$dev" ]]
    for pathToApp in "$keyboard" "$bundle"; do
        codesign --force --options runtime --sign "$dev" "$pathToApp"
        codesign --verify --strict "$pathToApp"
    done
    python3 - "$archive" "$dev" "$team" <<'PY'
import datetime,plistlib,sys
from pathlib import Path
root=Path(sys.argv[1])
app='Applications/Zerkalo.app'
meta=plistlib.loads((root/'Products'/app/'Contents/Info.plist').read_bytes())
props={key:meta[key] for key in ['CFBundleIdentifier','CFBundleShortVersionString','CFBundleVersion']}
props.update(ApplicationPath=app,Architectures=['arm64'],SigningIdentity=sys.argv[2],Team=sys.argv[3])
(root/'Info.plist').write_bytes(plistlib.dumps(dict(ApplicationProperties=props,ArchiveVersion=2,
    CreationDate=datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),Name='Zerkalo',SchemeName='Zerkalo')))
for dest in ('export','upload'):
    (root.parent/(dest+'.plist')).write_bytes(plistlib.dumps(dict(destination=dest,method='developer-id',
        signingStyle='automatic',teamID=sys.argv[3])))
PY
    ;;
export|upload)
    xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out/$1" -exportOptionsPlist "$out/$1.plist" -allowProvisioningUpdates
    ;;
finish)
    xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$out/final"
    ;;
*) echo 'Choose prepare, export, upload or finish'; exit 1;;
esac
