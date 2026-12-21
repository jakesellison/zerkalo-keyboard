#!/bin/zsh
set -eu
cd "${0:a:h}"
app="build/Zerkalo.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" build/cache
cp keyboard/Info.plist "$app"
cp engine/{words.txt,engine.js,Credits.txt,context.json} "$app/Resources"
cp assets/Zerkalo.icns "$app/Resources"
menu=assets/ZerkaloTemplate.imageset
tiffutil -cathidpicheck "$menu/ZerkaloTemplate.png" "$menu/ZerkaloTemplate@2x.png" \
    -out "$app/Resources/ZerkaloTemplate.tiff"
swiftc -O -module-cache-path build/cache keyboard/main.swift engine/Core.swift engine/Settings.swift engine/WordChoices.swift engine/PersonalWord.swift engine/ChoiceFeedback.swift keyboard/Suggestions.swift keyboard/Recent.swift keyboard/Predictions.swift keyboard/Feedback.swift -o "$app/MacOS/Zerkalo"
codesign --force -s - --options runtime build/Zerkalo.app
codesign --verify --strict build/Zerkalo.app
"$app/MacOS/Zerkalo" --test
swiftc -O -module-cache-path build/cache tools/Setup.swift -o build/setup
swiftc -O -module-cache-path build/cache tools/Probe.swift -o build/probe
