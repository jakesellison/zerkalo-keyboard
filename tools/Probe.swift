import Cocoa
import Carbon
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 600, height: 180), styleMask: [.titled, .closable],
    backing: .buffered, defer: false)
window.title = "Zerkalo input test"
let view = NSTextView(frame: window.contentView!.bounds)
view.font = NSFont.systemFont(ofSize: 24)
view.isAutomaticSpellingCorrectionEnabled = false
view.isAutomaticTextReplacementEnabled = false
window.contentView = view
window.center()
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(view)
app.activate(ignoringOtherApps: true)
let old = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
let filter = [kTISPropertyBundleID as String: "studio.redducks.inputmethod.Zerkalo"]
guard
    let src = (TISCreateInputSourceList(filter as CFDictionary, false).takeRetainedValue() as! [TISInputSource])
        .first
else { print("Enable Zerkalo in Keyboard settings first."); exit(3) }
func after(_ time: Double, _ body: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + time, execute: body)
}
func end(_ status: Int32) { print("Restored source", TISSelectInputSource(old)); exit(status) }
let aiTest = CommandLine.arguments.contains("--predictions")
let chainTest = CommandLine.arguments.contains("--chain")
let inlineTest = CommandLine.arguments.contains("--inline")
let adaptiveTest = CommandLine.arguments.contains("--adaptive")
if inlineTest { view.insertText("Test ", replacementRange: NSRange(location: 0, length: 0)) }
let sample =
    adaptiveTest
    ? "piopl⌘ ⇧ooulk  ⇧"
    : chainTest
        ? ",;n you ⌘⌘⌘"
        : inlineTest
            ? "piuji⌫i,y "
            : aiTest
                ? "ooulk you a you "
                : "ooulk  hillo ⌫⌫o ypinh ⌘hilloooulk piuji ⌫⌫⌫,y jun,yion;liy pin;li.inh pun,u;yion. ooulk⌘, "
var quiet = false, revealed = false, restored = false, cycled = false
var sawInline = false, removedInline = false
func inlineVisible() -> Bool {
    let pids = NSRunningApplication.runningApplications(
        withBundleIdentifier: "studio.redducks.inputmethod.Zerkalo"
    ).map { $0.processIdentifier }
    let caret = view.firstRect(
        forCharacterRange: NSRange(location: view.string.utf16.count, length: 0), actualRange: nil)
    let desktopTop = NSScreen.screens[0].frame.maxY
    guard
        let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return false }
    return windows.contains { entry in
        guard let pid = entry[kCGWindowOwnerPID as String] as? Int32, pids.contains(pid),
            let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat],
            let height = bounds["Height"], let x = bounds["X"], let y = bounds["Y"]
        else { return false }
        return abs(x - caret.minX) < 4 && abs(desktopTop - y - height / 2 - caret.midY) < 3
            && abs(height - caret.height) < 6
    }
}
var seenWords = 0
var sawAI = false
var sawFirstSpace = false
var sawNextChoice = false
var reopened = false
var prefixPreserved = false
func panelVisible() -> Bool {
    let pids = NSRunningApplication.runningApplications(
        withBundleIdentifier: "studio.redducks.inputmethod.Zerkalo"
    ).map { $0.processIdentifier }
    guard
        let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return false }
    return windows.contains { entry in
        guard let pid = entry[kCGWindowOwnerPID as String] as? Int32, pids.contains(pid),
            let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat],
            let height = bounds["Height"]
        else { return false }
        return abs(height - 76) < 2 || abs(height - 40) < 2
    }
}
let codes: [Character: UInt16] = [
    ".": 47, ";": 41, "j": 38, "a": 0, "h": 4, "i": 34, "l": 37, "o": 31, "u": 32, "k": 40, " ": 49, "⌘": 54,
    "⇧": 60, "⌫": 51, "y": 16, "p": 35, "n": 45, ",": 43,
]
func type(_ i: Int) {
    guard window.isKeyWindow else { print("Test window lost focus"); end(4); return }
    if i == sample.count {
        after(0.3) {
            if adaptiveTest {
                let undo = cycled && view.string == "piopl would "
                print(
                    "Quiet inline completion", quiet, "manual reveal", revealed, "right Shift restores literal",
                    restored, "undo cycle", undo)
                end(quiet && revealed && restored && undo ? 0 : 1)
                return
            }
            if chainTest {
                let ok = view.string == "can you take a look " && seenWords == 3
                print("Gray words at caret", seenWords, "three consecutive right Command taps", ok)
                end(ok ? 0 : 1)
                return
            }
            if inlineTest {
                let ok = sawInline && removedInline && view.string == "Test perfect " && !inlineVisible()
                print(
                    "Inline at caret", sawInline, "deleted cleanly", removedInline,
                    "continued typing and Space", ok)
                end(ok ? 0 : 1)
                return
            }
            if aiTest {
                print("AI inline word without panel", sawAI, "silent after left-side key", !panelVisible())
                end(sawAI && !panelVisible() && !inlineVisible() ? 0 : 1)
                return
            }
            let ok =
                view.string
                == "world hello typing hilloooulk perfect functionality penalizing punctuation. world, "
                && reopened && prefixPreserved
            print(
                "Corrected word before period and selected word before comma",
                view.string.hasSuffix("punctuation. world, "))
            print(
                "Slow Space", view.string.hasPrefix("world "), "right Command via input context",
                view.string.contains(" typing "), "no splitting", view.string.contains("hilloooulk "),
                "perfect completion and editing", view.string.contains("perfect "), "typo default",
                view.string.contains("functionality penalizing "), "backspace", reopened && prefixPreserved,
                "panel only on second tap", !sawFirstSpace && sawNextChoice)
            end(ok && !sawFirstSpace && sawNextChoice ? 0 : 1)
        }
        return
    }
    let ch = Array(sample)[i]
    for kind in [NSEvent.EventType.keyDown, .keyUp] {
        let cg = CGEvent(keyboardEventSource: nil, virtualKey: codes[ch]!, keyDown: kind == .keyDown)!
        cg.flags = []
        if ch == "⌘" || ch == "⇧" {
            cg.type = .flagsChanged
            let modifier: CGEventFlags =
                ch == "⌘"
                ? [.maskCommand, CGEventFlags(rawValue: 0x10)] : [.maskShift, CGEventFlags(rawValue: 0x04)]
            cg.flags = kind == .keyDown ? modifier : []
            _ = view.inputContext?.handleEvent(NSEvent(cgEvent: cg)!)
        } else {
            window.sendEvent(NSEvent(cgEvent: cg)!)
        }
    }
    after(
        adaptiveTest
            ? 0.18
            : chainTest
                ? (i == 7 ? 2.35 : 0.16)
                : inlineTest ? 0.20 : aiTest ? (i == 9 ? 1.65 : 0.08) : (i == 5 ? 1.4 : (i == 6 ? 0.16 : 0.07))
    ) {
        if adaptiveTest {
            if i == 4 { quiet = !panelVisible() && inlineVisible() && view.string == "peopl" }
            if i == 5 { revealed = panelVisible() && view.string == "peopl" }
            if i == 6 { revealed = revealed && view.string == "people " }
            if i == 7 { restored = view.string == "piopl " }
            if i == 14 { cycled = view.string == "piopl world " }
        }
        if chainTest && (7...9).contains(i) && inlineVisible() { seenWords += 1 }
        if inlineTest && i == 4 { sawInline = inlineVisible() && view.string == "Test perfe" }
        if inlineTest && i == 5 { removedInline = !inlineVisible() && view.string == "Test perf" }
        if aiTest && i == 9 { sawAI = !panelVisible() && inlineVisible() }
        if i == 5 { sawFirstSpace = panelVisible() }
        if i == 6 { sawNextChoice = panelVisible() }
        if ch == "⌫" && i < 16 {
            if Array(sample)[i - 1] == " " {
                reopened = view.hasMarkedText() && view.markedRange().length == 5
            } else {
                prefixPreserved = view.hasMarkedText() && view.string.hasSuffix("hell")
            }
        }
        type(i + 1)
    }
}
after(0.9) {
    guard TISSelectInputSource(src) == noErr else { print("Could not select Zerkalo"); end(5); return }
    after(1.0) { type(0) }
}
after(17) { end(2) }
app.run()
