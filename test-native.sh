#!/bin/zsh
set -eu
cd "${0:a:h}"
app=build/TestController.app/Contents
mkdir -p "$app/MacOS" "$app/Resources" build/cache
cp src/Info.plist "$app/"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier studio.redducks.ZerkaloTests" "$app/Info.plist"
cp build/{engine.js,words.txt,Credits.txt} "$app/Resources"
clang -fobjc-arc -c tests/Client.m -o build/test-client.o
swiftc -D CONTROLLER_TEST -module-cache-path build/cache src/main.swift src/Core.swift src/Settings.swift src/Suggestions.swift src/Recent.swift src/Predictions.swift tests/Controller.swift build/test-client.o -o "$app/MacOS/Zerkalo"
"$app/MacOS/Zerkalo" --test-native
