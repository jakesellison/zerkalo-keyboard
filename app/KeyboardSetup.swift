import Cocoa
import Carbon
import SwiftUI

enum KeyboardSetup: CaseIterable {
    case missing, update, unregistered, available, enabled, active
    static let identifier = "studio.redducks.inputmethod.Zerkalo"
    static let installedURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Input Methods/Zerkalo.app")

    static let embedded = Bundle.main.bundleURL.appending(path: "Contents/Helpers/Zerkalo.app")
    var enabled: Bool { self == .enabled || self == .active }
    var label: String {
        switch self {
        case .missing, .unregistered, .available: return "Set up keyboard"
        case .update: return "Update keyboard"
        case .enabled: return "Zerkalo inactive"
        case .active: return "Zerkalo active"
        }
    }

    static var isSelected: Bool {
        let current = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        guard let ptr = TISGetInputSourceProperty(current, kTISPropertyInputSourceID) else { return false }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String == identifier
    }
    static func read() -> Self {
        if let build = KeyboardInstall.version(embedded) {
            guard let installed = KeyboardInstall.version(installedURL) else { return .missing }
            if build > installed { return .update }
        }
        if isSelected { return .active }
        let filter = [kTISPropertyBundleID as String: identifier] as CFDictionary
        func listed(_ all: Bool) -> Bool {
            guard let sources = TISCreateInputSourceList(filter, all)?.takeRetainedValue() else { return false }
            return CFArrayGetCount(sources) > 0
        }
        if listed(false) { return .enabled }
        if listed(true) { return .available }
        return Bundle(url: installedURL)?.bundleIdentifier == identifier ? .unregistered : .missing
    }
}

struct SetupView: View {
    @ObservedObject var m: LabModel
    @State private var note = ""
    var sample: String { Composer.keys(for: "hello", hand: m.settings.typingHand) }
    var bundled: Bool { KeyboardInstall.version(KeyboardSetup.embedded) != nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.keyboard == .active ? "Zerkalo is active" : "Use Zerkalo in other apps").font(
                        .system(size: 18, weight: .semibold))
                    Text("Use either hand on a US QWERTY keyboard.").foregroundStyle(muted)
                }
            }
            if m.keyboard == .update {
                Text(
                    "Switch to your usual keyboard before updating. Log out and back in after the update to load the new version."
                )
            } else if m.keyboard == .missing && bundled {
                Text(
                    "Install the keyboard for your Mac account. You choose when to turn it on in Keyboard Settings."
                )
            } else if m.keyboard == .missing {
                Text(
                    "This build is for Practice. Download Zerkalo from zerkalo.ai to install the keyboard, or follow the source build instructions in CONTRIBUTING.md."
                )
            } else if m.keyboard == .unregistered {
                Text(
                    "macOS hasn’t found the keyboard yet. Click Register Keyboard to make it available in Keyboard Settings."
                )
            } else {
                if !m.keyboard.enabled {
                    step("1", "In Keyboard Settings, click Edit next to Input Sources.")
                    step(
                        "2", "Click +, search for Zerkalo under English and click Add. Review the macOS prompt."
                    )
                }
                if m.keyboard != .active {
                    step(
                        m.keyboard.enabled ? "1" : "3",
                        "Choose Zerkalo from the input menu in the menu bar. Keep your usual keyboard available to switch back."
                    )
                }
                HStack(spacing: 10) {
                    Text("TextEdit").foregroundStyle(muted)
                    Text(sample).mono()
                    Image(systemName: "space")
                    Image(systemName: "arrow.right").foregroundStyle(muted)
                    Text("hello").fontWeight(.semibold)
                }.accessibilityElement(children: .ignore).accessibilityLabel(
                    "In TextEdit, type " + sample.map(String.init).joined(separator: " ")
                        + " and press Space for hello.")
            }
            if !note.isEmpty { Text(note).foregroundStyle(muted) }
            HStack {
                Button("Check again") { m.updateSource() }.buttonStyle(.plain).foregroundStyle(muted)
                Spacer()
                Button(m.keyboard.enabled ? "Done" : "Not now") { m.showingSetup = false }
                    .buttonStyle(Action(primary: m.keyboard.enabled)).keyboardShortcut(.cancelAction)
                if bundled && (m.keyboard == .missing || m.keyboard == .update) {
                    Button(m.keyboard == .update ? "Update Keyboard" : "Install Keyboard") {
                        do {
                            let updating = m.keyboard == .update
                            if updating, KeyboardSetup.isSelected {
                                note = "Switch away from Zerkalo in the input menu first."
                                return
                            }
                            try KeyboardInstall.copy(
                                from: KeyboardSetup.embedded, to: KeyboardSetup.installedURL)
                            _ = TISRegisterInputSource(KeyboardSetup.installedURL as CFURL)
                            m.updateSource()
                            note =
                                updating
                                ? "Updated. Log out and back in to use the new keyboard."
                                : "Keyboard installed."
                        } catch { note = error.localizedDescription }
                    }.buttonStyle(Action(primary: true))
                } else if m.keyboard == .unregistered {
                    Button("Register Keyboard") {
                        if KeyboardSetup.read() == .unregistered {
                            _ = TISRegisterInputSource(KeyboardSetup.installedURL as CFURL)
                        }
                        m.updateSource()
                        if m.keyboard == .unregistered {
                            note = "If Zerkalo is still missing, log out and back in, then reopen Zerkalo."
                        }
                    }.buttonStyle(Action(primary: true))
                } else if m.keyboard == .available {
                    Button("Open Keyboard Settings") {
                        if !NSWorkspace.shared.open(
                            URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
                        {
                            note = "Open System Settings from the Apple menu, then select Keyboard."
                        }
                    }.buttonStyle(Action(primary: true))
                }
            }
        }.font(.system(size: 13)).foregroundStyle(ink).padding(26).frame(width: 456, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true).background(canvas)

    }
    func step(_ number: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(number).fontWeight(.semibold).foregroundStyle(muted)
            Text(text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}
