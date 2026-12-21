#!/bin/zsh
# Direct distribution only. A preview can never fall through to notarization.
set -euo pipefail
cd "${0:a:h}"
fail() { print -u2 -- "$*"; exit 1; }
mode=${1:-preview}
case "$mode" in
  preview) suffix="-UNSIGNED-PREVIEW"; label=" (Unsigned preview)" ;;
  release)
    suffix=""; label=""
    [[ -n ${TEAM_ID:-} && -n ${NOTARY_PROFILE:-} ]] ||
      fail "Set TEAM_ID and NOTARY_PROFILE for a signed release."
    [[ "$TEAM_ID" =~ '^[A-Z0-9]{10}$' ]] || fail "Invalid Apple team ID."
    identities=$(security find-identity -v)
    identity() {
      local matches
      matches=$(print -r -- "$identities" | awk -F'"' -v prefix="Developer ID $1: " -v team="($TEAM_ID)" \
        'index($2,prefix)==1 && substr($2,length($2)-length(team)+1)==team {print $2}')
      [[ -n "$matches" && "$matches" != *$'\n'* ]] || fail "Expected one valid Developer ID $1 identity for $TEAM_ID."
      print -r -- "$matches"
    }
    signing=$(identity Application)
    installer=$(identity Installer)
    [[ -z $(git status --porcelain) ]] || fail "Commit all changes before release."
    ;;
  *) fail "Usage: ./package.sh [preview|release]" ;;
esac

[[ $(uname -m) == arm64 ]] || fail "Build on Apple silicon without Rosetta."
export MACOSX_DEPLOYMENT_TARGET=26.0
keyboardVersion=$(plutil -extract CFBundleShortVersionString raw src/Info.plist)
version=$(plutil -extract CFBundleShortVersionString raw Lab/Info.plist)
[[ "$version" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || fail "Invalid Zerkalo version."
name="Zerkalo-$version-arm64$suffix.pkg"
mkdir -p build/packages
work=$(mktemp -d "$PWD/build/package.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
root="$work/root"
sourceDir="$work/source"
mkdir -p "$root/Library/Input Methods" "$root/Applications" "$sourceDir/build" "$work/resources"
# Keep local test reports, preferences, probes and previously built bundles out of staging.
if [[ "$mode" == release ]]; then
  git archive HEAD src Lab tests build.sh build-lab.sh test-native.sh build/{Credits.txt,engine.js,words.txt} | tar -x -C "$sourceDir"
else
  cp -R src Lab tests build.sh build-lab.sh test-native.sh "$sourceDir/"
  cp build/{Credits.txt,engine.js,words.txt} "$sourceDir/build/"
fi
(
  cd "$sourceDir"
  ./build.sh
  ./build-lab.sh
  swift -module-cache-path build/cache tests/Icons.swift
  if [[ "$mode" == release ]]; then
    ./test-native.sh
    ./build-lab.sh --test-app
    ./build-lab.sh --test
  fi
  mv build/Zerkalo.app "$root/Library/Input Methods/"
  mv "build/Applications/Zerkalo.app" "$root/Applications/"
)
for app in "$root/Applications/Zerkalo.app" "$root/Library/Input Methods/Zerkalo.app"; do
  if [[ "$mode" == release ]]; then
    codesign --force --sign "$signing" --timestamp --options runtime "$app"
  fi
  codesign --verify --strict --verbose=2 "$app"
done
# Separate destinations avoid installing parent folders such as ~/Library.
component() {
  local exe="$1" folder="$2" bundle="$3" ver="$4"
  sed "s/@BUNDLE@/$bundle/g" release/components.plist > "$work/$exe.plist"
  pkgbuild --root "$root/$folder" --identifier "studio.redducks.pkg.$exe" --version "$ver" \
    --install-location "/$folder" --component-plist "$work/$exe.plist" "$work/$exe.pkg"
}
component ZerkaloLab Applications "Zerkalo.app" "$version"
component Zerkalo "Library/Input Methods" Zerkalo.app "$keyboardVersion"
cp release/Resources/{Welcome,Finish}.rtf "$work/resources/"
sed -e "s/@KEYBOARD@/$keyboardVersion/g" -e "s/@VERSION@/$version/g" -e "s/@LABEL@/$label/g" release/Distribution.xml > "$work/Distribution"
opts=()
if [[ "$mode" == release ]]; then opts=(--sign "$installer" --timestamp); fi
pkg="$work/$name"
productbuild --distribution "$work/Distribution" --resources "$work/resources" --package-path "$work" \
  "${opts[@]}" "$pkg"
python3 release/verify.py "$pkg" "$mode" "$work/expanded"
if [[ "$mode" == release ]]; then
  pkgutil --check-signature "$pkg"
  xcrun notarytool submit "$pkg" --keychain-profile "$NOTARY_PROFILE" --wait --no-progress --output-format plist > "$work/result.plist"
  plutil -p "$work/result.plist"
  [[ $(plutil -extract status raw "$work/result.plist") == Accepted ]] || fail "Notarization failed."
  xcrun stapler staple "$pkg"
  xcrun stapler validate "$pkg"
  pkgutil --check-signature "$pkg"
  spctl --assess --type install --verbose=2 "$pkg"
fi
(cd "$work" && shasum -a 256 "$name" > "$name.sha256")
mv "$pkg" "$pkg.sha256" build/packages/
print "Built build/packages/$name"
