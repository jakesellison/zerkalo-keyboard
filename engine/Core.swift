import Cocoa
import InputMethodKit
import JavaScriptCore
import Carbon

extension NSEvent {
    // These Option combinations insert punctuation on a US keyboard.
    // Check the actual output so shortcuts and other layouts still pass through.
    var insertsTypographicMark: Bool {
        guard type == .keyDown, modifierFlags.contains(.option),
            modifierFlags.intersection([.command, .control]).isEmpty,
            let characters, characters.count == 1
        else { return false }
        return "–—…‘’“”".contains(characters)
    }
}

final class Engine {
    static let shared = Engine()
    private static let leftHanded = Engine(hand: .left)
    static func forHand(_ hand: TypingHand) -> Engine {
        hand == .left ? leftHanded : shared
    }
    let js = JSContext()!
    var decoder: JSValue?
    private(set) var hasBaseModel = false
    var lastRead = Date.distantPast
    private var appliedVocabulary = ""
    private var practice: PracticeProfile?
    func usePractice(_ profile: PracticeProfile?) {
        guard profile != practice, let decoder else { return }
        decoder.invokeMethod(
            "setPractice",
            withArguments: [
                profile?.substitutions ?? [:], profile?.omissions ?? [:], profile?.missedRepeats ?? false,
                profile?.readingVotes ?? [:],
            ])
        practice = profile
    }
    let vocabulary = URL.applicationSupportDirectory.appending(path: "FoldPractice/writing.txt")
    init(hand: TypingHand = .right) {
        guard let resources = Bundle.main.resourceURL,
            let script = try? String(
                contentsOf: resources.appendingPathComponent("engine.js"), encoding: .utf8),
            let words = try? String(contentsOf: resources.appendingPathComponent("words.txt"), encoding: .utf8)
        else { return }
        js.evaluateScript(script)
        var args: [Any] = [words, hand == .left]
        if let data = try? String(
            contentsOf: resources.appendingPathComponent("context.json"), encoding: .utf8),
            let model = js.objectForKeyedSubscript("JSON")?.invokeMethod("parse", withArguments: [data]),
            model.isObject, !model.isArray, js.exception == nil
        {
            args.append(model)
            hasBaseModel = true
        }
        js.exception = nil
        decoder = js.objectForKeyedSubscript("makeDecoder")?.call(withArguments: args)
        reload()
    }
    func reload(force: Bool = false) {
        guard !CommandLine.arguments.contains("--test"), !CommandLine.arguments.contains("--test-native"),
            !CommandLine.arguments.contains("--lab-test"), force || Date().timeIntervalSince(lastRead) > 3
        else { return }
        lastRead = Date()
        let source = (try? String(contentsOf: vocabulary, encoding: .utf8)) ?? ""
        applyVocabulary(source)
    }
    // Recheck the file on editor activation, but only rebuild the phrase
    // and completion indexes when the words actually change.
    @discardableResult func applyVocabulary(_ source: String) -> Bool {
        let words = String(source.prefix(20000))
        guard words != appliedVocabulary, let decoder else { return false }
        js.exception = nil
        decoder.invokeMethod("setWords", withArguments: [words])
        guard js.exception == nil else { return false }
        appliedVocabulary = words
        return true
    }
    func unresolved(_ raw: String) -> Bool {
        decoder?.invokeMethod("unresolved", withArguments: [raw])?.toBool() ?? false
    }
    func vocabularyWord(_ word: String) -> Bool {
        decoder?.invokeMethod("vocabularyWord", withArguments: [word])?.toBool() ?? false
    }
    func unknown(_ raw: String) -> Bool {
        decoder?.invokeMethod("unknown", withArguments: [raw])?.toBool() ?? false
    }
    func decode(
        _ raw: String, _ prefix: String, _ normal: Bool, _ oneHand: Bool, _ previous: String, _ learn: Bool,
        _ apostrophes: Bool = true
    ) -> [String] {
        defer { js.exception = nil }
        if let result = decoder?.invokeMethod(
            "decode", withArguments: [raw, prefix, normal, oneHand, true, previous, learn, apostrophes])?
            .toArray()
            as? [String], result.count >= 3
        {
            return result
        }
        return [raw, raw, raw]
    }
}

struct Composer {
    var settings = Settings()
    var engine: Engine { Engine.forHand(settings.typingHand) }
    func physicalKeys(_ text: String) -> String { Composer.keys(for: text, hand: settings.typingHand) }
    var raw = "", prefix = "", literal = false, normal = false, oneHand = false
    var readings = [String]()
    var choice: Int?
    var editBase: String?
    // Only a committed spelling should constrain new suffixes. A live
    // preview can still change as later keys disambiguate the prefix.
    private(set) var editingCommittedWord = false
    // The editor owns this stem. Use it for ranking and labels, never for replacement.
    private(set) var endingStem: String?
    var editingInitial = false
    var deferredChoices = false
    var revealed = false
    var contextual = false
    private(set) var nearbyWord: String?
    private(set) var recovery: String?
    var hasTerminator = false
    private(set) var afterApostrophe = false
    func afterMark(_ value: String) -> Composer {
        var next = Composer(settings: settings, normal: normal, oneHand: !normal)
        next.afterApostrophe = (value == "'" || value == "’") && final.last?.isLetter == true
        return next
    }
    func startsAnotherWord(_ text: String) -> Bool {
        guard hasTerminator, text.first?.isLetter == true else { return false }
        return engine.decoder?.invokeMethod("canExtend", withArguments: [raw])?.toBool() == false
    }
    // Case is a display/commit choice. Keep the decoder's keys and ranking intact.
    private(set) var uppercaseInitial: Bool?
    var sentenceInitial = false
    private(set) var savedCase: String? = nil
    // A missing decoder prefix alone can also mean a cursor move.
    static func sentenceStart(before text: String, complete: Bool) -> Bool {
        // Empty rich-text paragraphs can contain an invisible editor marker.
        let visible = text.filter { $0 != "\u{200B}" && $0 != "\u{FEFF}" }
        var tail = visible[...]
        while let ch = tail.last, "\"'“‘([{".contains(ch) { tail = tail.dropLast() }
        let separated = tail.last?.isWhitespace == true
        while let ch = tail.last, ch.isWhitespace {
            if ch.isNewline { return true }
            tail = tail.dropLast()
        }
        if tail.isEmpty { return complete }
        guard separated else { return false }
        while let ch = tail.last, "\"'”’)]}".contains(ch) { tail = tail.dropLast() }
        guard tail.last == "." else { return tail.last == "!" || tail.last == "?" }
        let token = tail.split(whereSeparator: { $0.isWhitespace }).last?.lowercased() ?? ""
        if token != "i." && token.count == 2 && token.first?.isLetter == true { return false }
        return !["mr.", "mrs.", "ms.", "dr.", "prof.", "st.", "e.g.", "i.e.", "vs."].contains(token)
    }
    // Track the actual Shift output independently of the folded key sequence.
    // Escape, undo and a switch to two hands must restore the physical input.
    private(set) var shiftedKeys = [Int: String]()
    private static let shiftedMarks = [";": ":", ",": "<", ".": ">", "/": "?"]
    var originalKeys: String {
        guard !shiftedKeys.isEmpty else { return raw }
        return raw.enumerated().map { shiftedKeys[$0.offset] ?? String($0.element) }.joined()
    }
    var choosingCapital: Bool { !raw.isEmpty && shiftedKeys[raw.count - 1] != nil }
    var spellingLetters: Bool { shiftedKeys.keys.contains(where: { $0 > 0 }) }
    func capitalKey(_ event: NSEvent) -> String? {
        guard !normal, !literal, raw.count < 48, event.modifierFlags.contains(.shift),
            event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
            let output = event.characters, output.count == 1
        else { return nil }
        if let key = output.lowercased().first, settings.typingHand.letters.contains(key) {
            return String(key)
        }
        // Preserve punctuation after ordinary words. Within an acronym,
        // Shift continues spelling and the literal mark remains selectable.
        guard settings.typingHand == .right, raw.isEmpty || choosingCapital else { return nil }
        let keys: [UInt16: String] = [41: ";", 43: ",", 47: ".", 44: "/"]
        guard let key = keys[event.keyCode], output == key || output == Self.shiftedMarks[key] else {
            return nil
        }
        return key
    }
    mutating func appendCapital(_ key: String, followsWord: Bool = false) {
        guard let ch = key.first, settings.typingHand.handles(ch), raw.count < 48 else { return }
        // Some editors commit a word before delivering Shift-/. An empty
        // draft there is still the end of a word, not necessarily a new Z.
        let preferQuestion =
            settings.caps != .off && settings.punctuation != .off && settings.typingHand == .right
            && key == "/" && raw.isEmpty && followsWord
        let prefix = shown
        shiftedKeys[raw.count] = Self.shiftedMarks[key] ?? key.uppercased()
        if raw.isEmpty { uppercaseInitial = true }
        raw += key
        showLetterOptions(for: ch, after: prefix, uppercase: true)
        if preferQuestion { readings = ["?", "?", "?", "Z"] }
    }
    private mutating func showLetterOptions(for ch: Character, after stem: String, uppercase: Bool) {
        endingStem = nil
        recovery = nil
        let partner = Self.mirrorKeys[ch] ?? Self.leftMirror[ch]
        let letters = [ch, partner].compactMap { $0 }.filter { $0.isLetter }
        var options = letters.map { stem + (uppercase ? $0.uppercased() : $0.lowercased()) }
        if !ch.isLetter {
            let mark = stem + (shiftedKeys[raw.count - 1] ?? String(ch))
            options.insert(mark, at: uppercase ? options.count : 0)
        }
        guard let first = options.first else { return }
        readings = [first, first] + options
        choice = nil; editBase = nil; editingInitial = false; deferredChoices = false
        revealed = false; contextual = false; nearbyWord = nil; hasTerminator = false
    }
    func formatted(_ word: String) -> String {
        guard let first = word.first, first.isLetter else { return word }
        guard let uppercaseInitial else {
            guard settings.caps != .off, sentenceInitial, !normal, !literal, !spellingLetters,
                word != savedCase,
                !(word == raw && readings.count > 1 && readings[1] != raw)
            else { return word }
            return first.uppercased() + word.dropFirst()
        }
        return (uppercaseInitial ? first.uppercased() : first.lowercased()) + word.dropFirst()
    }
    mutating func toggleInitial() {
        guard !raw.isEmpty, !literal, !normal else { return }
        uppercaseInitial = !(uppercaseInitial ?? (final.first?.isUppercase == true))
        // Tapping Shift after the first key also works for a single initial.
        // Keep the unshifted physical key for Escape and undo.
        if raw.count == 1, let ch = raw.first, uppercaseInitial == true, !choosingCapital,
            choice == nil, settings.typingHand.handles(ch)
        {
            shiftedKeys[0] = raw
            showLetterOptions(for: ch, after: "", uppercase: true)
        }
    }
    var final: String { formatted(choice.map { readings[$0] } ?? (readings.count > 1 ? readings[1] : raw)) }
    var shown: String {
        guard choice != nil else { return formatted(readings.first ?? raw) }
        // A cycled completion is still a preview until Space. Reopened words
        // are already committed, so keep their entire editable text.
        if editBase == nil, final.count > raw.count,
            physicalKeys(final).lowercased().hasPrefix(raw.lowercased())
        {
            return String(final.prefix(raw.count))
        }
        return final
    }
    var inlineEnding: String? {
        let stem = shown, word = final
        guard !normal, !literal, !editingInitial, !stem.isEmpty, word.count > stem.count,
            word.hasPrefix(stem), word.allSatisfy({ $0.isLetter })
        else { return nil }
        return String(word.dropFirst(stem.count))
    }
    mutating func reevaluate(previous: String = "") {
        // Apply sentence case after decoding so ranks, completions and
        // contraction repairs see the same keys with Smart Caps on or off.
        let automatic = sentenceInitial
        sentenceInitial = false
        savedCase = nil
        defer {
            sentenceInitial = automatic
            if automatic, let saved = engine.decoder?.invokeMethod("saved", withArguments: [raw]),
                saved.isString
            {
                savedCase = saved.toString()
            }
        }
        recovery = nil
        if endingStem == "" { endingStem = nil }
        nearbyWord = nil
        hasTerminator = false
        deferredChoices = false
        revealed = false
        contextual = false
        choice = nil
        engine.usePractice(settings.activeProfile)
        if let stem = endingStem, !raw.isEmpty, !normal, !literal {
            decodeEnding(after: stem)
            return
        }
        readings =
            raw.isEmpty
            ? []
            : engine.decode(
                raw, prefix, normal, oneHand, previous, settings.useLearnedCorrections,
                settings.punctuation != .off)
        if !normal && readings.count >= 3 {
            if settings.correction == .careful, final != raw,
                editKeys(final).lowercased() != raw.lowercased()
            {
                readings = [raw, raw, raw] + readings.dropFirst(2).filter { $0 != raw }
            } else if settings.correction == .bold, raw.count >= 6, final == raw, readings.count == 4,
                !raw.dropFirst().contains(where: { $0.isUppercase }),
                engine.unresolved(raw), readings[3].allSatisfy({ $0.isLetter }),
                engine.decoder?.invokeMethod("knownWord", withArguments: [readings[3]])?.toBool() == true
            {
                let pick = readings[3]
                let stem =
                    physicalKeys(pick).lowercased().hasPrefix(raw.lowercased())
                    ? String(pick.prefix(raw.count)) : pick
                readings = [stem, pick, pick, raw]
            }
        }
        if oneHand, !normal, !literal, !editingInitial, raw.count >= 4, raw.count <= 8, shown == final,
            settings.correction == .balanced || settings.correction == .bold,
            let pair = engine.decoder?.invokeMethod("nearby", withArguments: [raw, final, prefix])?.toArray()
                as? [String],
            pair.count == 2
        {
            nearbyWord = pair.first { $0 != final }
            readings = [pair[0], pair[0]] + pair + readings.dropFirst(2).filter { !pair.contains($0) }
        }
        // Promote an existing pronoun reading only. Keep the raw lowercase
        // choice available, and decode longer words from scratch as usual.
        if settings.caps != .off, !normal, !literal, !afterApostrophe, !editingInitial,
            uppercaseInitial == nil, raw.first == "i", raw.dropFirst().allSatisfy({ ",.;".contains($0) }),
            readings.dropFirst().first == raw,
            engine.decoder?.invokeMethod("saved", withArguments: ["i"])?.isString != true
        {
            let pronoun = "I" + raw.dropFirst()
            if readings.dropFirst(2).contains(pronoun) {
                readings = [pronoun, pronoun, pronoun] + readings.dropFirst(2).filter { $0 != pronoun }
            }
        }
        if settings.caps != .off, settings.punctuation != .off, !normal, !literal, !afterApostrophe,
            !editingInitial,
            final.lowercased() == "im", raw.lowercased() == physicalKeys("im"),
            engine.decoder?.invokeMethod("saved", withArguments: [raw])?.isString != true
        {
            readings = ["I'm", "I'm", "I'm"] + readings.dropFirst(2).filter { $0 != "I'm" }
        }
        // Only an explicit apostrophe following a word enables this bias.
        if afterApostrophe, !normal, !literal, raw.count <= 2,
            let ending = ["t", "s", "m", "d", "ll", "re", "ve"].first(where: { physicalKeys($0) == raw })
        {
            readings = [ending, ending, ending] + readings.dropFirst(2).filter { $0 != ending }
            if !readings.dropFirst(2).contains(raw) { readings.append(raw) }
        }
        if settings.typos == .strong, settings.correction == .balanced || settings.correction == .bold,
            !normal, !literal, !editingInitial, editBase == nil, !spellingLetters,
            readings.count == 3, readings[1] == raw, raw.count >= 6,
            let value = engine.decoder?.invokeMethod("restoredPair", withArguments: [raw]),
            value.isString, let pair = value.toString(), !pair.isEmpty
        {
            readings = [pair, pair, pair, raw]
        }
        includeOriginal()
        if !editingInitial { offerRecovery() }
    }

    // Only decorate the completed ranking. Leave the preview, Space choice
    // and all existing first-page options intact, including after a retry.
    private mutating func offerRecovery() {
        guard settings.correction == .balanced || settings.correction == .bold,
            !normal, !literal, !hasTerminator, choice == nil,
            shiftedKeys.isEmpty, (4...14).contains(raw.count), (3...5).contains(readings.count),
            let result = engine.decoder?.invokeMethod("dictionaryRecovery", withArguments: [raw, final]),
            result.isString, let word = result.toString(),
            !readings.dropFirst(2).contains(where: { $0.lowercased() == word })
        else { return }
        readings.insert(word, at: 3)
        recovery = word
    }

    mutating func removeRecovery() {
        guard let recovery, choice == nil else { return }
        if readings.indices.contains(3), readings[3] == recovery { readings.remove(at: 3) }
        self.recovery = nil
    }

    // Keep literal keys reachable on page one, after the leading choices.
    mutating func includeOriginal() {
        guard let index = readings.dropFirst(2).firstIndex(of: raw), index > 5 else { return }
        readings.remove(at: index)
        readings.insert(raw, at: 5)
    }
    // The user kept these letters when deleting. The same physical keys
    // can spell several prefixes, so do not silently pick a different one
    // (or commit the folded keys) when the replacement ending is unknown.
    private mutating func keepEditedPrefix() {
        guard editingCommittedWord, let base = editBase, !base.isEmpty, !normal, !literal, !editingInitial,
            !spellingLetters, !hasTerminator, readings.count >= 3
        else { return }
        let keys = editKeys(base)
        guard keys.lowercased() != base.lowercased(), raw.hasPrefix(keys), raw.count > keys.count else {
            return
        }
        let stem = base.lowercased()
        func extends(_ word: String) -> Bool {
            word.count > base.count && word.lowercased().hasPrefix(stem)
        }
        if extends(shown) && extends(final) { return }

        let options = readings.dropFirst(2)
        let replacement: String
        if let exact = options.first(where: {
            extends($0) && editKeys($0).lowercased() == raw.lowercased()
        }) {
            replacement = exact
        } else {
            // A new ending may disambiguate an earlier guess. Keep that
            // decoding when it is the only match; protect against falling
            // all the way back to mirrored keys.
            guard readings[1] == raw else { return }
            replacement = base + raw.dropFirst(keys.count)
        }
        removeRecovery()
        nearbyWord = nil
        contextual = false
        readings =
            [replacement, replacement, replacement]
            + readings.dropFirst(2).filter { formatted($0) != formatted(replacement) }
        includeOriginal()
        offerRecovery()
    }

    // A short opening is provisional until committed. "lo" might
    // mean "so", or it might just be the beginning of "look".
    private(set) var tentativeOpening = false

    mutating func reconsiderHand(requested: Bool) {
        guard normal, !literal, !afterApostrophe, raw.count >= 2,
            !editingInitial, choice == nil, endingStem == nil else { return }
        if !requested {
            guard sentenceInitial, raw.count <= 3,
                engine.decoder?.invokeMethod("shortOpening", withArguments: [raw])?.toBool() == true
            else { return }
        }
        var draft = self
        draft.normal = false
        draft.oneHand = requested
        draft.reevaluate()
        guard draft.suggestions != nil else { return }
        if requested {
            draft.revealed = true
        } else {
            guard draft.final.lowercased() != raw.lowercased(),
                draft.physicalKeys(draft.final.lowercased()) == raw.lowercased()
            else { return }
            draft.tentativeOpening = true
            // Keep the literal spelling a single thumb tap away.
            if let index = draft.readings.dropFirst(2).firstIndex(of: raw), index > 3 {
                draft.readings.remove(at: index)
                draft.readings.insert(raw, at: 3)
            }
        }
        self = draft
    }

    mutating func append(_ text: String) {
        if tentativeOpening && text.first?.isLetter == true {
            if choice == nil && !editingCommittedWord { normal = true }
            tentativeOpening = false
        }
        // A shifted initial still decodes a word. A second capital requests
        // exact spelling, keeping earlier letter decisions intact.
        if spellingLetters, text.count == 1,
            let ch = text.lowercased().first, settings.typingHand.handles(ch)
        {
            let stem = shown
            raw += text
            showLetterOptions(for: ch, after: stem, uppercase: false)
            return
        }
        if let base = editBase, editingInitial {
            raw = editKeys(base)
            editingInitial = false
        }
        let previous = choice == nil && editBase == nil ? shown : ""
        // These four keys double as letters. Keep the entire key sequence
        // editable so a following letter can still turn a comma into C.
        let possibleEnd = !normal && !literal && !raw.isEmpty && text.count == 1 && ",.;/".contains(text)
        let accepted = final
        let preserve = (choice != nil && !choosingCapital) || editingInitial || hasTerminator
        let completed = accepted != raw || preserve
        if possibleEnd { removeRecovery() }
        let options = readings.dropFirst(2)
        raw += text; reevaluate(previous: previous)
        if possibleEnd && completed
            && (preserve || final.hasSuffix(text) || (final == accepted && accepted.count > raw.count))
        {
            let punctuated = accepted + text
            var seen = Set<String>()
            let choices = ([punctuated] + options.map { $0 + text } + [raw]).filter { seen.insert($0).inserted }
            readings = [punctuated, punctuated] + choices
            nearbyWord = nil
            hasTerminator = true
            includeOriginal()
        }
        keepEditedPrefix()
    }
    // A supplied apostrophe has no physical key in this draft. Explicit
    // punctuation is committed separately by the host or Free typing.
    private func editKeys(_ text: String) -> String {
        physicalKeys(text.filter { $0 != "'" && $0 != "’" })
    }
    // Use the same verified editor range as sentence case. A clipped word,
    // identifier or path is not a reliable prefix.
    mutating func continueWord(before text: String, complete: Bool) {
        guard raw.isEmpty, !literal, !normal, !afterApostrophe else { return }
        let reverse = text.reversed()
        let letters = reverse.prefix { $0.isASCII && $0.isLetter }
        guard !letters.isEmpty else { return }
        if let boundary = reverse.dropFirst(letters.count).first {
            guard boundary.isWhitespace || "([{“‘\"".contains(boundary) else { return }
        } else if !complete { return }
        endingStem = String(letters.reversed())
    }

    private mutating func decodeEnding(after stem: String) {
        // Keep the familiar two-way choice for single-letter edits.
        if raw.count == 1, let key = raw.first, let other = Self.mirrorKeys[key] ?? Self.leftMirror[key],
            other.isLetter, engine.vocabularyWord(stem + raw), engine.vocabularyWord(stem + String(other))
        {
            readings = engine.decode(raw, "", false, oneHand, "", settings.useLearnedCorrections,
                settings.punctuation != .off)
            offerEndings(after: stem)
            return
        }
        let base = stem.lowercased()
        let keys = physicalKeys(base) + raw
        let full = engine.decode(keys, "", false, true, "", settings.useLearnedCorrections,
            settings.punctuation != .off)
        // Only the suffix goes into marked text, Escape, Space and undo.
        func suffix(_ word: String) -> String? {
            guard word.count > base.count, word.lowercased().hasPrefix(base) else { return nil }
            return String(word.dropFirst(base.count))
        }
        guard full.count >= 3 else { readings = [raw, raw, raw]; return }
        var accepted = suffix(full[1]) ?? raw
        if settings.correction == .careful, editKeys(accepted).lowercased() != raw.lowercased() {
            accepted = raw
        }
        var seen = Set<String>()
        let options = ([accepted] + full.dropFirst(2).compactMap(suffix) + [raw]).filter { seen.insert($0).inserted }
        readings = [suffix(full[0]) ?? accepted, accepted] + options
        includeOriginal()
    }

    mutating func offerEndings(after stem: String) {
        guard !normal, !literal, raw.count == 1, let key = raw.first, key.isLowercase,
            let other = Self.mirrorKeys[key] ?? Self.leftMirror[key], other.isLetter,
            shown == raw || shown == String(other)
        else { return }
        let first = shown, second = first == raw ? String(other) : raw
        let pair = !stem.isEmpty && engine.vocabularyWord(stem + first) && engine.vocabularyWord(stem + second)
        guard pair || stem.isEmpty || shown != final else { return }
        endingStem = pair ? stem : ""
        readings = [first, first, first, second]
    }
    // Delete exactly one visible character. Decoding the shorter sequence
    // immediately can put the erased suffix right back in the editor.
    mutating func back() {
        tentativeOpening = false
        recovery = nil
        hasTerminator = false
        let before = shown
        let shorter = String(before.dropLast())
        raw = raw.count == before.count ? String(raw.dropLast()) : editKeys(shorter)
        if !shiftedKeys.isEmpty { shiftedKeys = shiftedKeys.filter { $0.key < raw.count } }
        if raw.isEmpty { uppercaseInitial = nil; editingCommittedWord = false; endingStem = nil }
        if choosingCapital, let ch = raw.last {
            showLetterOptions(for: ch, after: String(shorter.dropLast()), uppercase: true)
            choice = readings.dropFirst(2).firstIndex(of: shorter)
            return
        }
        editBase = shorter.isEmpty ? nil : shorter
        editingInitial = !shorter.isEmpty
        nearbyWord = nil
        revealed = false
        contextual = false
        choice = nil
        readings = shorter.isEmpty ? [] : [shorter, shorter, shorter]
        deferredChoices = raw.count >= 2
    }
    mutating func restoreChoices() {
        guard deferredChoices else { return }
        let kept = shown
        // The visible stem can differ from the keys after a typo repair.
        // Decode what the next key will extend, but preserve Escape and Space.
        let physical = raw
        if !normal && !literal { raw = editKeys(kept) }
        reevaluate()
        let lookup = raw
        raw = physical
        // Never offer reconstructed lookup keys as something the user typed.
        var seen = Set([kept])
        let options = readings.dropFirst(2).map { $0 == lookup ? physical : $0 }
        readings = [kept, kept, kept] + options.filter { seen.insert(formatted($0)).inserted }
        includeOriginal()
        if lookup == physical { offerRecovery() }
    }
    private static let mirrorKeys = Dictionary(uniqueKeysWithValues: zip("qwertasdfgzxcvb", "poiuy;lkjh/.,mn"))
    private static let leftMirror = Dictionary(uniqueKeysWithValues: mirrorKeys.map { ($1, $0) })
    static func keys(for text: String) -> String { keys(for: text, hand: .right) }
    static func keys(for text: String, hand: TypingHand) -> String {
        let map = hand == .left ? leftMirror : mirrorKeys
        return text.map { ch in
            let key = Character(ch.lowercased())
            guard ch.isLetter, let paired = map[key] else { return String(ch) }
            return ch.isUppercase ? paired.uppercased() : String(paired)
        }.joined()
    }
    // Keep the accepted spelling under Space. Put exact alternatives
    // within one thumb tap, even after a previous manual selection.
    mutating func reopenChoices() {
        let kept = final
        let selected = choice ?? 2
        guard readings.indices.contains(selected) else { return }
        // A default literal fallback is not an explicit spelling choice.
        // Resume the saved draft as it was before Space, including its
        // preview, choices and physical keys. Explicit picks stay pinned.
        if choice == nil, !normal, !literal, readings[1] == raw, shown != kept,
            !engine.vocabularyWord(raw)
        {
            revealed = true
            return
        }
        let current = readings[selected]
        let others = readings.dropFirst(2).filter { $0 != current }
        func exact(_ word: String) -> Bool {
            word != raw && editKeys(word).lowercased() == raw.lowercased()
        }
        readings = Array(readings.prefix(2)) + [current] + others.filter(exact) + others.filter { !exact($0) }
        choice = 2
        editingCommittedWord = true
        editBase = kept
        editingInitial = true
        revealed = true
    }
    mutating func cycle() {
        restoreChoices()
        guard readings.count > 3 else { return }
        choice = choice.map { ($0 - 1) % (readings.count - 2) + 2 } ?? 3
        if editBase != nil { editBase = final; editingInitial = true }
    }
    // A two-key pronoun can finish before hand detection has enough evidence.
    // Never switch the following word into one-hand mode on that evidence alone.
    mutating func resolvePronoun() {
        guard settings.caps == .strong, normal, !literal, !editingInitial, choice == nil,
            !afterApostrophe, settings.typingHand == .right,
            raw == "i" || (raw == "im" && settings.punctuation != .off),
            engine.decoder?.invokeMethod("saved", withArguments: [raw])?.isString != true
        else { return }
        let word = raw == "i" ? "I" : "I'm"
        readings = [word, word, word, raw]
    }
    // Only the active draft can change. The phrase prefix is already in
    // memory and contains no text from another document or input field.
    var endsDirectQuestion: Bool {
        guard settings.punctuation == .strong, !normal, !literal, !editingInitial, choice == nil,
            !prefix.isEmpty, prefix.count < Self.contextLimit
        else { return false }
        let word = final.hasSuffix(".") ? String(final.dropLast()) : final
        guard !word.isEmpty, word.allSatisfy(\.isLetter) else { return false }
        let words = (prefix + word).lowercased().split(separator: " ")
        let start = ["what", "when", "where", "why", "how", "who", "which"].contains(words[0]) ? 1 : 0
        return words.count > start + 1
            && [
                "do", "does", "did", "are", "is", "am", "will", "would", "can", "could", "should", "have",
                "has", "was", "were",
            ].contains(words[start])
            && ["you", "we", "i", "they", "he", "she", "it", "this", "that"].contains(words[start + 1])
    }

    mutating func prepareWordCommit() {
        resolvePronoun()
        guard !normal, !literal, editBase == nil, !editingInitial, choice == nil,
            !choosingCapital, !spellingLetters, readings.count >= 3
        else { return }
        let period = raw.hasSuffix(".") && final.hasSuffix(".")
        let keys = period ? String(raw.dropLast()) : raw
        let punctuation = period ? (endsDirectQuestion ? "?" : ".") : ""
        var word = period ? String(readings[1].dropLast()) : readings[1]
        if settings.typos != .off, settings.correction == .balanced || settings.correction == .bold,
            !revealed, shiftedKeys.isEmpty, uppercaseInitial == nil, endingStem == nil,
            (6...20).contains(keys.count), keys.allSatisfy({ $0.isASCII && $0.isLowercase }),
            word.lowercased() == keys, !engine.vocabularyWord(keys)
        {
            // A period doubles as X and can hide the unpunctuated choices.
            let options =
                period
                ? engine.decode(
                    keys, prefix, normal, oneHand, "", settings.useLearnedCorrections,
                    settings.punctuation != .off) : readings
            let candidates = options.dropFirst(2)
            if let pick = candidates.first(where: { $0 != keys }), pick.count == keys.count, pick != recovery,
                engine.decoder?.invokeMethod("transposedReading", withArguments: [keys, [pick]])?.toString()
                    == pick
            {
                word = pick
            }
        }
        let result = word + punctuation
        if result != readings[1] {
            readings = [result, result, result] + readings.dropFirst(2).filter { $0 != result }
        }
    }

    mutating func finish(space: Bool, exact: Bool = false, acceptCompletion: Bool = false) -> String {
        let word = exact ? originalKeys : (!space && !acceptCompletion && inlineEnding != nil ? shown : final)
        if space {
            if !exact && word != raw && !(normal && (word == "I" || word == "I'm")) {
                normal = false; oneHand = true
            }
            // A committed delimiter ends this context. Check the accepted
            // word, since a comma in the physical keys can also mean C.
            prefix =
                endingStem == nil && word.allSatisfy { $0.isASCII && $0.isLetter }
                ? String((prefix + word + " ").suffix(Self.contextLimit)) : ""
        } else {
            prefix = ""; oneHand = false
        }
        sentenceInitial = false; savedCase = nil; uppercaseInitial = nil; shiftedKeys = [:];
        afterApostrophe = false; endingStem = nil; tentativeOpening = false
        editingCommittedWord = false
        raw = ""; readings = []; choice = nil; editBase = nil; editingInitial = false; deferredChoices = false;
        nearbyWord = nil; recovery = nil
        revealed = false; contextual = false; hasTerminator = false
        return word
    }
    static let contextLimit = 120
}

struct Suggestions: Equatable {
    var entry: WordEntry? = nil
    let words: [String]
    let selected: Int
    var original: Int? = nil
    var next = [String]()
    var allowsDisclosure = false
    var expanded = false
    var limited = false
    var page: Range<Int> {
        if limited { return 0..<min(2, words.count) }
        let offset = (selected / 4) * 4
        return offset..<min(offset + 4, words.count)
    }
}

extension Composer {
    enum Presentation: Int { case full, compact, hidden }
    var confidence: Presentation { visibility(adaptive: false) }
    private func visibility(adaptive: Bool) -> Presentation {
        let args: [Any] = [raw, final, Array(readings.dropFirst(2)), contextual, adaptive]
        let score = engine.decoder?.invokeMethod("confidence", withArguments: args)?.toInt32() ?? 0
        return Presentation(rawValue: Int(score)) ?? .full
    }
    var presentation: Presentation {
        guard !revealed, choice == nil, editBase == nil, !editingInitial, readings.count > 3 else {
            return .full
        }
        if hasTerminator { return .hidden }
        if tentativeOpening && settings.panels == .adaptive { return .compact }
        if (choosingCapital || endingStem != nil || recovery != nil) && settings.panels != .manual {
            return .full
        }
        switch settings.panels {
        case .adaptive: return visibility(adaptive: true)
        case .full: return .full
        case .manual: return .hidden
        }
    }
    var suggestions: Suggestions? {
        guard !normal,
            choosingCapital || endingStem != nil || raw.count >= 2
                || (oneHand && raw.count == 1 && readings.dropFirst(2).contains(where: { $0.count > 1 })),
            readings.count > 3
        else { return nil }
        let words = Array(readings.dropFirst(2))
        if let stem = endingStem {
            let original = stem.isEmpty || engine.vocabularyWord(stem + raw) ? nil : words.firstIndex(of: raw)
            return Suggestions(words: words.map { stem + formatted($0) }, selected: (choice ?? 2) - 2,
                original: original)
        }
        // Preserve indices for click, review and undo. An unrecognized
        // literal is a fallback action, never a word recommendation.
        let original = choosingCapital || engine.vocabularyWord(raw) ? nil : words.firstIndex(of: raw)
        return Suggestions(words: words.map(formatted), selected: (choice ?? 2) - 2, original: original)
    }
}

// Owned by one active editor. Nothing from one editor carries into another.
final class Forecast {
    var hand: TypingHand = .right
    private var engine: Engine { Engine.forHand(hand) }
    private(set) var context = ""
    private(set) var paths = [[String]]()
    var heads: [String] { paths.compactMap(\.first) }

    func clear() {
        context = ""
        paths.removeAll()
    }

    func merge(_ phrases: [String]) {
        let previous = context.lowercased().split(separator: " ").last.map(String.init) ?? ""
        for phrase in phrases where paths.count < 6 {
            let words = phrase.split(whereSeparator: { $0.isWhitespace }).prefix(4).map {
                String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".,!?:;\"“”"))
            }
            guard let first = words.first, first.lowercased() != previous,
                !heads.contains(where: { $0.lowercased() == first.lowercased() }),
                words.allSatisfy({ w in
                    !w.isEmpty && w.count <= 22 && w.allSatisfy { $0.isASCII && $0.isLetter }
                })
            else { continue }
            guard engine.vocabularyWord(first) else { continue }
            paths.append(words)
        }
    }

    func begin(_ prefix: String, mode: Prediction = .phrases) {
        let continuation = paths.filter { path in
            guard let head = path.first else { return false }
            return path.count > 1
                && (context + head + " ").suffix(Composer.contextLimit).lowercased() == prefix.lowercased()
        }.map { $0.dropFirst().joined(separator: " ") }
        clear()
        guard mode != .off, prefix.count <= Composer.contextLimit,
            prefix.allSatisfy({ $0 == " " || ($0.isASCII && $0.isLetter) })
        else { return }
        context = prefix
        let matches =
            engine.decoder?.invokeMethod("continuations", withArguments: [prefix])?.toArray() as? [String] ?? []
        merge(matches + continuation)
    }
}

extension Composer {
    // Permit an exact dictionary word to take priority over a predicted
    // extension. A late answer never changes the selected word.
    mutating func consider(_ candidates: [String], late: Bool = false) {
        guard oneHand, !normal, !raw.isEmpty, choice == nil, !editingInitial, !revealed, !hasTerminator,
            !final.contains("'"),
            !choosingCapital, !spellingLetters, endingStem == nil,
            !raw.dropFirst().contains(where: { $0.isUppercase }), readings.count >= 3
        else { return }
        let key = raw.lowercased()
        let matches = candidates.filter {
            $0.lowercased() == nearbyWord || physicalKeys($0).lowercased().hasPrefix(key)
        }.map {
            raw.first?.isUppercase == true ? $0.prefix(1).uppercased() + $0.dropFirst() : $0
        }
        guard let top = matches.first else { return }
        // A forecast must rank the original choices, even when it arrives late.
        removeRecovery()
        let existing = Array(readings.dropFirst(2))
        var selected = final, shownWord = shown
        let exact = matches.first { $0.count == raw.count && existing.contains($0) }
        let personal = engine.decoder?.invokeMethod("saved", withArguments: [raw])?.isString == true
        if !late && editBase == nil && !personal && raw.count >= 2 {
            if let exact, final != raw {
                let phrase = engine.decoder?.invokeMethod("phraseChoice", withArguments: [prefix, existing])?
                    .toString()
                if phrase?.lowercased() != final.lowercased() {
                    selected = exact; shownWord = exact
                    contextual = exact == top
                }
            } else if settings.correction != .careful && raw.count >= 3 && final == raw
                && engine.unresolved(raw) && top.count <= raw.count + 5
            {
                selected = top
                shownWord = String(top.prefix(raw.count))
            }
        }
        var unique = Set<String>()
        let options = ([selected] + matches + existing).filter { unique.insert($0).inserted }
        readings = [shownWord, selected] + options
        includeOriginal()
        offerRecovery()
    }
}
