import Cocoa

// Only an explicit Save can change the dictionary. The literal spelling stays
// in the non-activating panel, separate from marked text and practice traces.
struct WordEntry: Equatable {
    static let add = -101, cancel = -102
    enum Phase { case idle, focused, editing }
    enum Action { case redraw, save, cancel, pass }
    var phase = Phase.idle
    var word = ""
    var error = ""
    private var commandDown: TimeInterval?
    var active: Bool { phase != .idle }

    mutating func handle(_ event: NSEvent, hand: TypingHand, canFocus: Bool) -> Action? {
        let flags = event.modifierFlags.intersection([.shift, .command, .control, .option])
        if event.type == .keyDown && event.keyCode == 48 && flags.isEmpty && (active || canFocus) {
            if event.isARepeat { return .redraw }
            if active { return .cancel }
            phase = .focused
            return .redraw
        }
        guard active else { return nil }
        if event.type == .flagsChanged {
            defer { commandDown = event.keyCode == hand.command && flags == .command ? event.timestamp : nil }
            if event.keyCode == hand.command, flags.isEmpty, let down = commandDown,
                (0..<0.8).contains(event.timestamp - down)
            {
                return activate()
            }
            return .redraw
        }
        commandDown = nil
        guard event.type == .keyDown, flags.subtracting(.shift).isEmpty else { return .pass }
        if event.keyCode == 53 { return .cancel }
        if [36, 76].contains(event.keyCode) || (phase == .focused && event.keyCode == 49) {
            return event.isARepeat ? .redraw : activate()
        }
        guard phase == .editing else { return .pass }
        error = ""
        if event.keyCode == 51 {
            if !word.isEmpty { word.removeLast() }
        } else if let text = event.characters, text.count == 1, let ch = text.first, ch.isASCII && ch.isLetter {
            if word.count < 48 { word += text } else { error = "48 letters maximum" }
        } else if event.keyCode == 49 || event.characters?.first?.isASCII == true {
            error = "Use A–Z only"
        } else {
            return .pass
        }
        return .redraw
    }
    mutating func activate() -> Action {
        if phase != .editing { phase = .editing; return .redraw }
        if word.isEmpty { error = "Type a word first"; return .redraw }
        return .save
    }
}

enum PersonalWords {
    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    // Serialize app edits and keyboard additions across processes. Always read
    // the latest contents under the coordinator before replacing the file.
    @discardableResult static func update(
        at url: URL, edit: (String) throws -> String
    ) throws -> String {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var error: NSError?
        var result: Result<String, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { path in
            result = Result {
                let old = fm.fileExists(atPath: path.path) ? try String(contentsOf: path, encoding: .utf8) : ""
                let new = try edit(old)
                guard new.count <= 20000 else { throw Failure("Dictionary full. Edit it in Zerkalo.") }
                if old != new { try new.write(to: path, atomically: true, encoding: .utf8) }
                return new
            }
        }
        if let error { throw error }
        guard let result else { throw Failure("Couldn’t open the dictionary.") }
        return try result.get()
    }

    static func add(_ word: String, to url: URL) throws -> String {
        guard (1...48).contains(word.count), word.allSatisfy({ $0.isASCII && $0.isLetter })
        else { throw Failure("Use 1–48 letters, A–Z.") }
        return try update(at: url) { old in
            var lines = old.components(separatedBy: "\n")
            if let i = lines.firstIndex(where: {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == word.lowercased()
            }) {
                if lines[i].trimmingCharacters(in: .whitespacesAndNewlines) == word { return old }
                lines[i] = word
                return lines.joined(separator: "\n")
            }
            return old + (old.isEmpty || old.hasSuffix("\n") ? "" : "\n") + word + "\n"
        }
    }
}

extension Composer {
    var canAddWord: Bool {
        !normal && !literal && !hasTerminator && !choosingCapital && endingStem == nil && raw.count >= 2
    }

    // Unknown names may have no plausible readings at all. Still provide the
    // action for this draft without introducing a candidate into the decoder.
    var liveChoices: Suggestions? {
        if let suggestions { return suggestions }
        guard canAddWord, raw.count >= 3, raw == final, engine.unresolved(raw),
            revealed || settings.panels != .manual
        else { return nil }
        return Suggestions(words: [raw], selected: 0, original: 0)
    }

    mutating func choosePersonalWord(_ word: String) {
        let prior = prefix
        self = Composer(
            settings: settings, raw: physicalKeys(word), prefix: prior, oneHand: true,
            readings: [word, word, word], choice: 2)
    }
}
