#!/bin/zsh
set -eu
cd "${0:a:h}"
app="build/Zerkalo.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" build/cache
cp src/Info.plist "$app"
cp build/{words.txt,engine.js,Credits.txt} "$app/Resources"
cp src/Zerkalo.icns "$app/Resources"
menu=src/ZerkaloTemplate.imageset
tiffutil -cathidpicheck "$menu/ZerkaloTemplate.png" "$menu/ZerkaloTemplate@2x.png" \
    -out "$app/Resources/ZerkaloTemplate.tiff"
swiftc -O -module-cache-path build/cache src/main.swift src/Core.swift src/Settings.swift src/Suggestions.swift src/Recent.swift src/Predictions.swift -o "$app/MacOS/Zerkalo"
codesign --force -s - --options runtime build/Zerkalo.app
codesign --verify --strict build/Zerkalo.app
"$app/MacOS/Zerkalo" --test
swiftc -O -module-cache-path build/cache src/Setup.swift -o build/setup
swiftc -O -module-cache-path build/cache src/Probe.swift -o build/probe
