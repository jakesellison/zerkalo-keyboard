#!/bin/zsh
set -eu
cd "${0:a:h}"
mode=${1:-}
if (( $# > 1 )) && [[ $# != 2 || $mode != --regress || ( $2 != --context && $2 != --conservative ) ]]; then
  echo "Use --regress with --context or --conservative" >&2
  exit 2
fi

case "$mode" in
  "")
    name="Applications/Zerkalo"
    args=(-O)
    ;;
  --test-app)
    name="Private/App Tests"
    args=(-D LAB_TEST -D SETTINGS_TEST tests/App.swift)
    ;;
  --test)
    name="Private/Lab Tests"
    args=(-D LAB_TEST tests/Lab.swift)
    ;;
  --regress-codex|--regress-sentences|--test-omissions|--omissions|--evaluate|--baseline|--regress)
    name="Private/Practice Evaluation"
    args=(-O -D EVALUATE tools/Evaluate.swift tools/Omissions.swift
          tools/SentenceRegression.swift tools/SentencePlan.swift tests/InteriorGaps.swift)
    ;;
  *)
    echo "Unknown mode: $mode. See CONTRIBUTING.md for build and test commands." >&2
    exit 1
    ;;
esac

app="build/$name.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" build/cache
cp app/Info.plist "$app/"
if [[ "$name" == Private/* ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier studio.redducks.ZerkaloLabTests" "$app/Info.plist"
fi
cp engine/{engine.js,words.txt,Credits.txt,context.json} assets/Zerkalo.icns "$app/Resources"
if [[ "$mode" == "--regress-sentences" ]]; then
  cat tools/legacy-review.js >> "$app/Resources/engine.js"
fi
menu=assets/ZerkaloTemplate.imageset
tiffutil -cathidpicheck "$menu/ZerkaloTemplate.png" "$menu/ZerkaloTemplate@2x.png" -out "$app/Resources/ZerkaloTemplate.tiff"
swiftc -module-cache-path build/cache engine/*.swift app/*.swift "${args[@]}" -o "$app/MacOS/Zerkalo"
codesign --force -s - --options runtime "build/$name.app"
codesign --verify --strict "build/$name.app"
if [[ "$name" == Private/* ]]; then
  "$app/MacOS/Zerkalo" --lab-test "$@"
fi
