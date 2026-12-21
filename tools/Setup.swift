import Foundation
import Carbon
import Cocoa
let target = "studio.redducks.inputmethod.Zerkalo"
func prop(_ src: TISInputSource, _ key: CFString) -> String {
    guard let p = TISGetInputSourceProperty(src, key) else { return "" }
    return String(describing: Unmanaged<AnyObject>.fromOpaque(p).takeUnretainedValue())
}
func sources(_ all: Bool) -> [TISInputSource] {
    let filters = [kTISPropertyBundleID as String: target]
    return TISCreateInputSourceList(filters as CFDictionary, all).takeRetainedValue() as! [TISInputSource]
}
func current() -> String {
    prop(TISCopyCurrentKeyboardInputSource().takeRetainedValue(), kTISPropertyInputSourceID)
}
let arg = CommandLine.arguments.dropFirst().first ?? "status"
if arg == "register" {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Input Methods/Zerkalo.app")
    print("Register", TISRegisterInputSource(url as CFURL))
    Thread.sleep(forTimeInterval: 0.8)
}
print("Current", current())
for src in sources(true) {
    print(
        "Detected", prop(src, kTISPropertyInputSourceID), prop(src, kTISPropertyLocalizedName), "enabled",
        prop(src, kTISPropertyInputSourceIsEnabled))
    if arg == "enable" { print("Enable", TISEnableInputSource(src)) }
    if arg == "disable" { print("Disable", TISDisableInputSource(src)) }
    if arg == "select" { print("Select", TISSelectInputSource(src)) }
}
