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
    case off = "Off", phrases = "Phrases", smart = "Phrases + AI"
}
enum Panels: String, Codable, CaseIterable {
    case adaptive = "Adaptive", full = "Always", manual = "On demand"
}
struct AppRule: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var correction: Correction
    var prediction: Prediction
}
struct Settings: Codable, Equatable {
    // Optional for preferences written by 0.15.0.
    var appearance: Theme?
    // Older preferences omit the hand and keep their original right-hand layout.
    var hand: TypingHand?
    var typingHand: TypingHand { hand ?? .right }
    var correction = Correction.balanced
    var prediction = Prediction.smart
    var panels = Panels.adaptive
    var cycleSpace = true
    var useThumb = true
    var undoShift = true
    var symbolShortcut: Bool?
    var smartCaps: Bool?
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
    static var file: URL {
        URL.applicationSupportDirectory.appending(path: "Zerkalo Keyboard/settings.json")
    }
    static func read(from url: URL = file) throws -> Settings {
        let data: Data
        do { data = try Data(contentsOf: url) } catch CocoaError.fileReadNoSuchFile { return Settings() }
        var settings = try JSONDecoder().decode(Settings.self, from: data)
        if settings.learnedAssistance == nil { settings.learnedAssistance = settings.learn }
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
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
    func forApp(_ id: String?) -> Settings {
        var copy = self
        if let rule = rules.first(where: { $0.id == id }) {
            copy.correction = rule.correction
            copy.prediction = rule.prediction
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
