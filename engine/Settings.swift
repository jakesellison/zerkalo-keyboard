import Cocoa

enum Theme: String, Codable, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

enum TypingHand: String, Codable, CaseIterable {
    case left = "Left", right = "Right"
    var command: UInt16 { self == .left ? 55 : 54 }
    var shift: UInt16 { self == .left ? 56 : 60 }
    var letters: String { self == .left ? "qwertasdfgzxcvb" : "yuiophjklnm" }
    func handles(_ key: Character) -> Bool {
        letters.contains(key) || (self == .right && ";,./".contains(key))
    }
    var other: TypingHand { self == .left ? .right : .left }
}

enum Correction: String, Codable, CaseIterable {
    case careful = "Careful", balanced = "Balanced", bold = "Bold", disabled = "Off"
}
enum Prediction: String, Codable, CaseIterable {
    case off = "Off", phrases = "Phrases"
    init(from decoder: Decoder) throws {
        let source = try decoder.singleValueContainer()
        let value = try source.decode(String.self)
        if value == "Phrases + AI" { self = .phrases; return }
        guard let mode = Self(rawValue: value) else {
            throw DecodingError.dataCorruptedError(in: source, debugDescription: "Unknown next-word mode")
        }
        self = mode
    }
}
enum Caps: String, Codable, CaseIterable {
    case off = "Off", standard = "Standard", strong = "Strong"
}
enum Punctuation: String, Codable, CaseIterable {
    case off = "Off", standard = "Standard", strong = "Strong"
}
enum Typos: String, Codable, CaseIterable {
    case off = "Off", standard = "Standard", strong = "Strong"
}
enum Panels: String, Codable, CaseIterable {
    case adaptive = "Adaptive", full = "Always", manual = "On demand"
}
// A nil choice follows Typing. Learning consent belongs to the app rule,
// so resetting typing preferences never starts or clears a session.
struct TypingOverrides: Codable, Equatable {
    var correction: Correction?
    var prediction: Prediction?
    var panels: Panels?
    var hand: TypingHand?
    var smartCaps: Bool?
    var capsLevel: Caps?
    var punctuationLevel: Punctuation?
    var typoLevel: Typos?
    var learnedAssistance: Bool?
    var useThumb: Bool?
    var undoShift: Bool?
    var symbolShortcut: Bool?
    var cycleSpace: Bool?
}

struct AppRule: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    // Keep resolved values for older keyboard builds and the feedback gate.
    var correction: Correction
    var prediction: Prediction
    var overrides: TypingOverrides?
    mutating func resolve(corrections: Correction, nextWords: Prediction) {
        if overrides == nil {
            // Old rules copied both values on creation. Keep explicit exclusions.
            overrides = TypingOverrides(
                correction: correction == corrections && correction != .disabled ? nil : correction,
                prediction: prediction == nextWords && prediction != .off ? nil : prediction)
        }
        if let old = overrides?.smartCaps {
            if overrides?.capsLevel == nil { overrides?.capsLevel = old ? .standard : .off }
            overrides?.smartCaps = nil
        }
        correction = overrides?.correction ?? corrections
        prediction = overrides?.prediction ?? nextWords
        // Re-enabling corrections must never silently resume a stopped session.
        if !allowsFeedback && learningSession != nil { setLearning(false) }
    }
    var feedbackID: UUID?
    var learningSession: UUID?
    var learningStarted: Date?
    var learningEnd: Date? { learningStarted?.addingTimeInterval(86400) }
    var isLearning: Bool {
        allowsFeedback && learningSession != nil && (learningEnd ?? .distantPast) > Date()
    }
    var allowsFeedback: Bool {
        guard correction != .disabled, !id.isEmpty else { return false }
        let lower = id.lowercased()
        guard
            ![
                "studio.redducks.zerkalolab", "studio.redducks.zerkalolab.private",
                "studio.redducks.inputmethod.zerkalo",
            ].contains(lower)
        else { return false }
        return !["terminal", "iterm", "1password", "bitwarden", "keychain", "passwords", "keepass"].contains {
            lower.contains($0)
        }
    }
    mutating func setLearning(_ enabled: Bool) {
        if enabled && feedbackID == nil { feedbackID = UUID() }
        learningSession = enabled ? UUID() : nil
        learningStarted = enabled ? Date() : nil
    }
}
struct Settings: Codable, Equatable {
    // Optional for preferences written by 0.15.0.
    var appearance: Theme?
    // Older preferences omit the hand and keep their original right-hand layout.
    var hand: TypingHand?
    var typingHand: TypingHand { hand ?? .right }
    var correction = Correction.balanced
    var prediction = Prediction.phrases
    var panels = Panels.adaptive
    var cycleSpace = true
    var useThumb = true
    var undoShift = true
    var symbolShortcut: Bool?
    var smartCaps: Bool?
    var capsLevel: Caps?
    var punctuationLevel: Punctuation?
    var typoLevel: Typos?
    var caps: Caps {
        get { capsLevel ?? (smartCaps == true ? .standard : .off) }
        set { capsLevel = newValue; smartCaps = newValue != .off }
    }
    var punctuation: Punctuation {
        get { punctuationLevel ?? .standard }
        set { punctuationLevel = newValue }
    }
    var typos: Typos {
        get { typoLevel ?? .off }
        set { typoLevel = newValue }
    }
    var learn = true
    // Migrate the old combined switch once. Training and use are independent thereafter.
    var learnedAssistance: Bool?
    var useLearnedCorrections: Bool {
        get { learnedAssistance ?? learn }
        set { learnedAssistance = newValue }
    }
    var practiceCounts: [String: PracticeCounts]?
    var practiceProfiles: [String: PracticeProfile]?
    var forgetPracticeBefore: Date?
    var activeProfile: PracticeProfile? {
        guard useLearnedCorrections, correction == .balanced || correction == .bold else { return nil }
        let base = practiceProfiles?[typingHand.rawValue]
        return practiceCounts?[typingHand.rawValue]?.applying(to: base) ?? base
    }
    var rules = [AppRule]()
    mutating func syncRules() {
        for i in rules.indices { rules[i].resolve(corrections: correction, nextWords: prediction) }
    }
    mutating func addRule(id: String, name: String) {
        rules.append(
            AppRule(
                id: id, name: name, correction: correction, prediction: prediction, overrides: TypingOverrides()
            ))
    }
    static var file: URL {
        URL.applicationSupportDirectory.appending(path: "Zerkalo Keyboard/settings.json")
    }
    static func read(from url: URL = file) throws -> Settings {
        let data: Data
        do { data = try Data(contentsOf: url) } catch CocoaError.fileReadNoSuchFile { return Settings() }
        var settings = try JSONDecoder().decode(Settings.self, from: data)
        if settings.learnedAssistance == nil { settings.learnedAssistance = settings.learn }
        settings.syncRules()
        return settings
    }
    // Never process an excluded editor with defaults if its rules are unreadable.
    static func keyboard(for editor: String?, from url: URL = file) -> Settings {
        do { return try read(from: url).forApp(editor) } catch {
            var bypass = Settings()
            bypass.correction = .disabled
            bypass.prediction = .off
            return bypass
        }
    }
    func save(to url: URL = file) throws {
        // Protect the original even if the file changed while the app was open.
        _ = try Self.read(from: url)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var resolved = self
        resolved.syncRules()
        try JSONEncoder().encode(resolved).write(to: url, options: .atomic)
    }
    func forApp(_ id: String?) -> Settings {
        var copy = self
        if let index = rules.firstIndex(where: { $0.id == id }) {
            copy.rules[index].resolve(corrections: correction, nextWords: prediction)
            let rule = copy.rules[index]
            copy.correction = rule.correction
            copy.prediction = rule.correction == .disabled ? .off : rule.prediction
            if let local = rule.overrides {
                copy.panels = local.panels ?? panels
                copy.hand = local.hand ?? hand
                if let caps = local.capsLevel { copy.caps = caps }
                copy.punctuation = local.punctuationLevel ?? punctuation
                copy.typos = local.typoLevel ?? typos
                copy.learnedAssistance = local.learnedAssistance ?? learnedAssistance
                copy.useThumb = local.useThumb ?? useThumb
                copy.undoShift = local.undoShift ?? undoShift
                copy.symbolShortcut = local.symbolShortcut ?? symbolShortcut
                copy.cycleSpace = local.cycleSpace ?? cycleSpace
            }
        }
        return copy
    }
}

// Compact, per-hand evidence. No practice passages or keystroke logs cross
// into the input method. A substitution key is target letter + physical key.
struct PracticeProfile: Codable, Equatable {
    var substitutions = [String: Double]()
    var omissions = [String: String]()
    var missedRepeats = false
    var readingVotes: [String: Int]?
    var count: Int {
        substitutions.count + omissions.count + (missedRepeats ? 1 : 0) + (readingVotes?.count ?? 0)
    }
}

// Only fixed categories and aggregate counts cross the process boundary.
// Never store a token, a sequence of keys, a timestamp, or an app identifier.
struct PracticeCounts: Codable, Equatable {
    var repeats = 0
    var substitutions = [String: Int]()
    // Versioned pairs of common vocabulary IDs, aggregated across Free typing.
    var readingVotes: [String: Int]?

    var count: Int { repeats + substitutions.values.reduce(0, +) + (readingVotes?.values.reduce(0, +) ?? 0) }

    func applying(to base: PracticeProfile?) -> PracticeProfile {
        var result = base ?? PracticeProfile()
        result.readingVotes = readingVotes?.filter { $0.value >= 3 }
        if repeats >= 3 { result.missedRepeats = true }
        for (pair, n) in substitutions where n >= 3 {
            // Confirmed choices alone have no denominator. Give them a small
            // fixed weight and keep stronger evidence from labeled practice.
            result.substitutions[pair] = max(result.substitutions[pair] ?? 0, 0.12)
        }
        return result
    }
}

// Physical keys are always read in US QWERTY order, on the selected side.
// The first two rows put 1…5 and 6…0 under the same fingers on either hand.
struct SymbolPad {
    let hand: TypingHand
    private(set) var page = 0
    private var number = false
    init(hand: TypingHand) { self.hand = hand }
    private static let pages = [
        Array("1234567890!',.?"),
        Array("@#$%&()-:;\"+=/_"),
        Array("[]{}|<>\\~`*^−×÷"),
    ]
    var keys: [Character] { Array(hand == .right ? "yuiophjkl;nm,./" : "qwertasdfgzxcvb") }
    var symbols: [Character] { Self.pages[page] }
    var nextTitle: String { ["Symbols", "More", "Numbers"][page] }
    mutating func advance() { page = (page + 1) % Self.pages.count }
    func output(_ key: String) -> String? {
        guard key.count == 1, let c = key.lowercased().first else { return nil }
        if let i = keys.firstIndex(of: c) { return String(symbols[i]) }
        return c.isASCII && c.isNumber ? String(c) : nil
    }
    // A lone mark is one-shot. In a number, keep separators available for
    // decimals, dates and times and go back to the digit page after each one.
    mutating func keepOpen(after value: String) -> Bool {
        if value.first?.isNumber == true { number = true }
        page = 0
        return number && (value.first?.isNumber == true || ".,:/-".contains(value))
    }
}

extension TypingHand {
    var option: UInt16 { self == .right ? 61 : 58 }
}

// A modifier chord cancels the tap. No narrow double-tap or hold threshold.
struct PadShortcut {
    private var pressed: UInt16?
    private var released: TimeInterval?
    mutating func action(_ e: NSEvent, hand: TypingHand, open: Bool) -> String? {
        let prior = pressed
        pressed = nil
        guard e.type == .flagsChanged, e.keyCode == hand.option || (open && e.keyCode == hand.shift) else {
            return nil
        }
        let flags = e.modifierFlags.intersection([.command, .control, .shift, .option, .function])
        let option = e.keyCode == hand.option
        if flags == (option ? .option : .shift) { pressed = e.keyCode }
        guard flags.isEmpty, prior == e.keyCode, e.timestamp != released else { return nil }
        released = e.timestamp
        return option ? "⌥" : "⇧"
    }
}
