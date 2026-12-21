#!/bin/zsh
set -eu
cd "${0:a:h}"
app=build/TestController.app/Contents
mkdir -p "$app/MacOS" "$app/Resources" build/cache
cp keyboard/Info.plist "$app/"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier studio.redducks.ZerkaloTests" "$app/Info.plist"
cp engine/{engine.js,words.txt,Credits.txt,context.json} "$app/Resources"
clang -fobjc-arc -c tests/Client.m -o build/test-client.o
swiftc -D CONTROLLER_TEST -module-cache-path build/cache engine/*.swift keyboard/*.swift tests/Controller.swift build/test-client.o -o "$app/MacOS/Zerkalo"
"$app/MacOS/Zerkalo" --test-native "$@"
