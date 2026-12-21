import Cocoa

// Only an explicit Save can change the dictionary. The literal spelling stays
// in the non-activating panel, separate from marked text and practice traces.
struct WordEntry: Equatable {
    static let add = -101, cancel = -102, context = -103
    enum Phase { case idle, focused, cycling, editing }
    enum Action { case redraw, save, cancel, pass }
    var phase = Phase.idle
    var word = ""
    // An editor-owned prefix is already committed. Display and save it with
    // the new spelling, but only insert the editable suffix in the host.
    var fixedPrefix = ""
    var spelling: String { fixedPrefix + word }
    var error = ""
    var example = ""
    var includeExample = true
    var savedContext: String { includeExample ? example : "" }
    mutating func offerContext(_ prefix: String) {
        guard phase == .editing, example.isEmpty else { return }
        for token in prefix.split(separator: " ").suffix(3).reversed() {
            guard token.allSatisfy({ $0.isASCII && $0.isLetter }),
                token.count + example.count < 28
            else { break }
            example = String(token) + (example.isEmpty ? "" : " " + example)
        }
    }
    private var commandDown: TimeInterval?
    var active: Bool { phase != .idle }

    // The plus is a panel action, never a candidate or a learning vote.
    // A subsequent Command tap resumes the composer's normal wrap to word 1.
    mutating func focusAfterLast(_ choices: Suggestions?) -> Bool {
        if phase == .cycling {
            self = WordEntry()
            return false
        }
        guard phase == .idle, let choices, !choices.words.isEmpty,
            choices.selected == choices.words.count - 1
        else { return false }
        phase = .cycling
        return true
    }

    mutating func handle(_ event: NSEvent, hand: TypingHand, canFocus: Bool) -> Action? {
        let flags = event.modifierFlags.intersection([.shift, .command, .control, .option])
        if event.type == .keyDown && event.keyCode == 48 && flags.isEmpty && (active || canFocus) {
            if event.isARepeat { return .redraw }
            if phase == .editing, !example.isEmpty {
                includeExample.toggle()
                return .redraw
            }
            if active { return .cancel }
            phase = .focused
            return .redraw
        }
        guard active else { return nil }
        if event.type == .flagsChanged {
            if phase == .cycling && event.keyCode == hand.command { return nil }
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
        if [36, 76].contains(event.keyCode) || ((phase == .focused || phase == .cycling) && event.keyCode == 49)
        {
            return event.isARepeat ? .redraw : activate()
        }
        guard phase == .editing else { return .pass }
        error = ""
        if event.keyCode == 51 {
            if !word.isEmpty { word.removeLast() }
        } else if let text = event.characters, text.count == 1, let ch = text.first, ch.isASCII && ch.isLetter {
            if spelling.count < 48 { word += text } else { error = "48 letters maximum" }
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

    static func add(_ word: String, context: String = "", to url: URL) throws -> String {
        guard (1...48).contains(word.count), word.allSatisfy({ $0.isASCII && $0.isLetter })
        else { throw Failure("Use 1–48 letters, A–Z.") }
        guard context.count <= 28, context.allSatisfy({ $0 == " " || ($0.isASCII && $0.isLetter) })
        else { throw Failure("Invalid example") }
        return try update(at: url) { old in
            var lines = old.components(separatedBy: "\n")
            for line in context.isEmpty ? [word] : [word, context + " " + word] {
                if let i = lines.firstIndex(where: {
                    $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == line.lowercased()
                }) {
                    if lines[i].trimmingCharacters(in: .whitespacesAndNewlines) != line { lines[i] = line }
                } else {
                    if lines.last == "" { lines.removeLast() }
                    lines.append(line)
                    lines.append("")
                }
            }
            return lines.joined(separator: "\n")
        }
    }
}

extension Composer {
    // The action belongs to a live draft, independent of whether the
    // choices are words, single letters, shifted symbols or acronyms.
    var canAddWord: Bool { !normal && !literal && !raw.isEmpty }

    var liveChoices: Suggestions? {
        if let suggestions { return suggestions }
        guard canAddWord else { return nil }
        // Keep quiet drafts quiet until the user explicitly asks for choices.
        // Do not add a synthetic candidate to the decoder or change Space.
        guard revealed || (settings.panels != .manual
            && (choosingCapital || (raw.count >= 2 && raw == final && engine.unresolved(raw))))
        else { return nil }
        let text = (endingStem ?? "") + final
        return Suggestions(words: [text], selected: 0, original: !choosingCapital && raw == final ? 0 : nil)
    }

    mutating func choosePersonalWord(_ word: String, preservingPracticeInput: Bool = false) {
        // Explicit spelling owns its capitalization. Keep the actual input
        // and first guess for Practice scoring, even if every key changed.
        let keys = preservingPracticeInput ? raw : physicalKeys(word)
        let guess = preservingPracticeInput && readings.count > 1 ? formatted(readings[1]) : word
        self = Composer(
            settings: settings, raw: keys, prefix: prefix, oneHand: true,
            readings: [word, guess, word], choice: 2)
    }
}
