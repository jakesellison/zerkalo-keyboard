import Cocoa
import SwiftUI
import Carbon

// Only the frontmost practice window handles sample input. No event tap,
// Accessibility permission, input monitoring or global shortcut.
final class PracticeWindow: NSWindow {
    weak var lab: LabModel?
    var pending: UInt16?
    var padShortcut = PadShortcut()
    override func sendEvent(_ event: NSEvent) {
        if lab?.recording != nil && IsSecureEventInputEnabled() { lab?.stopRecording() }
        if event.type == .keyDown, event.keyCode == 51, let lab, lab.done, lab.page == .practice,
            isKeyWindow, attachedSheet == nil, !event.isARepeat, !IsSecureEventInputEnabled(),
            event.modifierFlags.intersection([.command, .shift, .control, .option]).isEmpty
        {
            lab.editLastWord(); return
        }
        if event.type == .keyDown, event.keyCode == 40,
            event.modifierFlags.intersection([.command, .shift, .control, .option]) == .command,
            isKeyWindow, attachedSheet == nil
        {
            lab?.openSearch(); return
        }
        guard let lab, lab.running, lab.page == .practice, isKeyWindow, attachedSheet == nil,
            !IsSecureEventInputEnabled()
        else { pending = nil; padShortcut = PadShortcut(); super.sendEvent(event); return }
        if lab.exercise.isEmpty { lab.recording?.physical(event) }
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if (event.type == .keyDown || event.type == .flagsChanged), lab.entryEvent(event) {
            pending = nil; padShortcut = PadShortcut(); return
        }
        if lab.exercise.isEmpty, lab.settings.symbolShortcut != false,
            let action = padShortcut.action(event, hand: lab.settings.typingHand, open: lab.pad != nil)
        {
            pending = nil; lab.press(action); return
        }
        if event.type == .flagsChanged {
            let code = event.keyCode
            if (code == lab.settings.typingHand.command && flags == .command)
                || (code == lab.settings.typingHand.shift && flags == .shift)
            {
                pending = code
            } else {
                if flags.isEmpty && pending == code {
                    lab.press(code == lab.settings.typingHand.command ? "⌘" : "⇧")
                }
                pending = nil
            }
        }
        if event.type == .keyDown {
            pending = nil
            if event.keyCode == 125 && flags == .option { lab.press("⌥↓"); return }
            if event.keyCode == 48 { super.sendEvent(event); return }
            if lab.exercise.isEmpty, event.insertsTypographicMark, let text = event.characters {
                lab.press(text); return
            }
            if flags.intersection([.command, .control, .option]).isEmpty {
                if lab.pad == nil, let key = lab.composer.capitalKey(event) {
                    lab.press(key, capital: true)
                    return
                }
                switch event.keyCode {
                case 36, 76: if !event.isARepeat { lab.press("Return") }
                case 49: if !event.isARepeat { lab.press("Space") }
                case 51: lab.press("⌫")
                case 53: lab.press("Esc")
                default: if let text = event.characters { lab.press(text) }
                }
                return
            }
        }
        super.sendEvent(event)
    }
}
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: PracticeWindow!
    var item: NSStatusItem!
    let lab = LabModel(test: CommandLine.arguments.contains("--lab-test"))
    func applicationDidFinishLaunching(_ note: Notification) {
        let test = CommandLine.arguments.contains("--lab-test")
        window = PracticeWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1010, height: 750),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = "Zerkalo"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        (lab.settings.appearance ?? .system).apply()
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = false
        window.delegate = self
        window.lab = lab
        let host = NSHostingView(
            rootView: RootView(m: lab).frame(minWidth: 940, minHeight: 654).ignoresSafeArea())
        // Switching pages must never resize the enclosing window to fit a new view.
        host.sizingOptions = [.minSize]
        host.safeAreaRegions = []
        window.contentView = host
        window.setFrame(NSRect(x: 0, y: 0, width: 1010, height: 750), display: true)
        window.center()
        let main = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "About Zerkalo", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: "")
        appMenu.addItem(withTitle: "Welcome to Zerkalo…", action: #selector(welcome(_:)), keyEquivalent: "")
            .target = self
        appMenu.addItem(withTitle: "Keyboard Setup…", action: #selector(setupKeyboard(_:)), keyEquivalent: "")
            .target = self
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Quit Zerkalo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        let edit = NSMenu(title: "Edit")
        for (title, key, sel) in [
            ("Undo", "z", "undo:"), ("Redo", "Z", "redo:"), ("Cut", "x", "cut:"), ("Copy", "c", "copy:"),
            ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:"),
        ] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(sel), keyEquivalent: key)
        }
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        let win = NSMenu(title: "Window")
        win.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = win
        NSApp.mainMenu = main
        if !test {
            for case let name? in [
                kTISNotifySelectedKeyboardInputSourceChanged, kTISNotifyEnabledKeyboardInputSourcesChanged,
            ] {
                DistributedNotificationCenter.default().addObserver(
                    self, selector: #selector(inputSourceChanged(_:)),
                    name: Notification.Name(name as String), object: nil, suspensionBehavior: .coalesce)
            }
            func pruneChoices() {
                ChoiceStore.work.async {
                    if let s = try? Settings.read() { ChoiceStore.shared.maintain(s) }
                }
            }
            pruneChoices()
            Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in pruneChoices() }
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let glyph = NSImage(named: "ZerkaloTemplate")
            glyph?.isTemplate = true; glyph?.size = NSSize(width: 18, height: 18)
            item.button?.image =
                glyph ?? NSImage(systemSymbolName: "keyboard", accessibilityDescription: "Zerkalo")
            item.button?.toolTip = "Zerkalo"
            let menu = NSMenu()
            for page in Page.keyboardPages + Page.labPages {
                let action = menu.addItem(
                    withTitle: page.rawValue + "…", action: #selector(go(_:)), keyEquivalent: "")
                action.target = self; action.representedObject = page.rawValue
            }
            menu.addItem(.separator())
            menu.addItem(
                withTitle: "Quit Zerkalo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            item.menu = menu
        }
        show()
        _ = Engine.shared
        #if SETTINGS_TEST
            // A nested run loop inside a main queue block cannot service SwiftUI .task updates.
            Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in runChecks(self) }
        #elseif LAB_TEST
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { runChecks(self) }
        #endif
    }
    @objc func inputSourceChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.lab.updateSource() }
    }
    @objc func welcome(_ sender: Any?) {
        show()
        if window.attachedSheet == nil { lab.openWelcome() }
    }
    @objc func setupKeyboard(_ sender: Any?) {
        show()
        if window.attachedSheet == nil { lab.openSetup() }
    }
    @objc func go(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String, let page = Page(rawValue: name) {
            lab.page = page; show()
        }
    }
    func show() {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func windowWillClose(_ notification: Notification) {
        lab.pause()
        NSApp.setActivationPolicy(.accessory)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show(); return true
    }
    func windowDidResignKey(_ notification: Notification) {
        window.pending = nil; window.padShortcut = PadShortcut(); lab.pause()
    }
    func windowDidBecomeKey(_ notification: Notification) {
        lab.updateSource(); if !lab.dirty { lab.loadWords() }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        lab.stopRecording()
        guard lab.dirty else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Save dictionary changes?"
        alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Cancel");
        alert.addButton(withTitle: "Discard")
        switch alert.runModal() {
        case .alertFirstButtonReturn: lab.saveWords(); return lab.dirty ? .terminateCancel : .terminateNow
        case .alertSecondButtonReturn: return .terminateCancel
        default: return .terminateNow
        }
    }
}
#if EVALUATE
    if CommandLine.arguments.contains("--regress-sentences") {
        Task { @MainActor in
            do { try await evaluateSentences(); exit(0) } catch {
                print("Could not replay sentence reviews:", error.localizedDescription); exit(2)
            }
        }
        dispatchMain()
    }
    try evaluatePractice()
#else
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.run()
#endif
