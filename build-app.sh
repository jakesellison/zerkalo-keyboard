#!/bin/zsh
set -eu
cd "${0:a:h}"
if [[ $# -gt 1 && ( "$1" != "--regress" || ( "$2" != "--context" && "$2" != "--conservative" ) || $# -ne 2 ) ]]; then
  echo "Use --regress with --context or --conservative" >&2
  exit 2
fi
name="Applications/Zerkalo"
args=(-O)
sources=(app/*.swift)
if [[ "${1:-}" == "--regress-codex" || "${1:-}" == "--regress-sentences" || "${1:-}" == "--test-omissions" || "${1:-}" == "--omissions" || "${1:-}" == "--evaluate" || "${1:-}" == "--baseline" || "${1:-}" == "--regress" ]]; then
  name="Private/Practice Evaluation"
  args=(-O -D EVALUATE tools/Evaluate.swift tools/Omissions.swift tools/SentenceRegression.swift tools/SentencePlan.swift tests/InteriorGaps.swift)
elif [[ "${1:-}" == "--test-app" ]]; then
  name="Private/App Tests"
  args=(-D LAB_TEST -D SETTINGS_TEST tests/App.swift)
elif [[ "${1:-}" == "--test" ]]; then
  name="Private/Lab Tests"
  args=(-D LAB_TEST tests/Lab.swift)
elif [[ -n "${1:-}" ]]; then
  echo "Usage: ./build-app.sh [--test-app|--test|--evaluate|--test-omissions|--omissions|--baseline|--regress-codex|--regress-sentences|--regress [--context|--conservative]]" >&2
  exit 1
fi
app="build/$name.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" build/cache
cp app/Info.plist "$app/"
if [[ "$name" == Private/* ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier studio.redducks.ZerkaloLabTests" "$app/Info.plist"
fi
cp engine/{engine.js,words.txt,Credits.txt,context.json} assets/Zerkalo.icns "$app/Resources"
if [[ "${1:-}" == "--regress-sentences" ]]; then
  cat tools/legacy-review.js >> "$app/Resources/engine.js"
fi
menu=assets/ZerkaloTemplate.imageset
tiffutil -cathidpicheck "$menu/ZerkaloTemplate.png" "$menu/ZerkaloTemplate@2x.png" -out "$app/Resources/ZerkaloTemplate.tiff"
swiftc -module-cache-path build/cache engine/Core.swift engine/Settings.swift engine/WordChoices.swift engine/PersonalWord.swift engine/ChoiceFeedback.swift "${sources[@]}" "${args[@]}" -o "$app/MacOS/Zerkalo"
codesign --force -s - --options runtime "build/$name.app"
codesign --verify --strict "build/$name.app"
if [[ "$name" == Private/* ]]; then
  "$app/MacOS/Zerkalo" --lab-test "$@"
fi
