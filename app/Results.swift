import Foundation

struct Stroke: Codable {
    var ms: Int
    var key: String
    var raw: String
    var preview: String
    var suggestion: String
    var alternatives: [String]
    var forecastHeads: [String]?
    var modelAdditions: [String]?
    var confidence: String
    var reason: String
}
struct Trial: Identifiable, Codable {
    var id = UUID()
    var target: String?
    var raw: String
    var guess: String
    var chosen: String
    var confidence: String
    var reason: String
    var steps: [Stroke]
    var duration: Double
    var hand: TypingHand?  // Older saved trials used the right-hand layout.
    // Legacy reports may lack a count of ignored opposite-hand letters.
    var offHandKeys: Int?
    var firstHit: Bool? { target.map { $0.lowercased() == guess.lowercased() } }
    var finalHit: Bool? { target.map { $0.lowercased() == chosen.lowercased() } }
    var deleted: Int { steps.filter { $0.key == "⌫" }.count }
    var saved: Int { max(0, chosen.count + 1 - steps.filter { $0.key != "Auto" }.count) }
    var recovered: Bool { finalHit == true && (firstHit == false || deleted > 0) }
    var result: String {
        if finalHit == false { return "Missed" }
        if recovered { return "Recovered" }
        if guess != chosen { return "Changed" }
        if firstHit == true { return "Matched" }
        return "Accepted"
    }
}
// In-order practice actions survive reopens and edits across word boundaries.
// Never record arbitrary NSEvents, app shortcuts, or keys outside this exercise.
struct PracticeInput: Codable {
    let ms: Int
    let word: Int
    let key: String
    let source: String
}
struct Report: Codable {
    var version = "Zerkalo Lab 3"
    var trials: [Trial]
    var draft: [Stroke]
    var intended: String?
    var test: TestDetails?
    var inputs: [PracticeInput]?
}

struct TestDetails: Codable {
    var completedAt: Date
    var appVersion: String
    var passage: String
    var wpm: String
    var rawWPM: String
    var accuracy: String
    var keyScore: KeyScore?
    var firstGuess: String
    var correction: Correction
    var prediction: Prediction
    var panels: Panels
    var rightCommand: Bool
    var doubleSpace: Bool
    var rightShift: Bool
    var learn: Bool
}
extension Composer {
    var level: String {
        if raw.isEmpty { return "—" }
        switch confidence {
        case .hidden: return "High"
        case .compact: return "Medium"
        case .full: return "Low"
        }
    }
    var reason: String {
        if raw.isEmpty { return "" }
        if editingInitial && choice != nil { return "Reopened word" }
        if choice != nil { return "Selected manually" }
        if editingInitial { return "Edited prefix" }
        if contextual { return "Matches the preceding phrase" }
        if engine.decoder?.invokeMethod("saved", withArguments: [raw])?.isString == true {
            return "Personal dictionary"
        }
        if inlineEnding != nil { return "Likely word completion" }
        if final == raw { return engine.unresolved(raw) ? "No exact match" : "Literal reading" }
        if Composer.keys(for: final, hand: settings.typingHand).lowercased() != raw.lowercased() {
            return "Spelling repair"
        }
        return "Exact mirrored keys"
    }
}

enum AttemptFilter: String, CaseIterable {
    case all = "All words", missed = "Missed", recovered = "Recovered"
    static func initial(for results: LabResults, session: Bool) -> Self {
        !session && results.guided.contains { $0.finalHit == false } ? .missed : .all
    }
    func rows(in trials: [Trial], newestFirst: Bool) -> [Trial] {
        let rows = trials.filter { t in
            switch self {
            case .all: return true
            case .missed: return t.finalHit == false
            case .recovered: return t.recovered
            }
        }
        return newestFirst ? Array(rows.reversed()) : rows
    }
}

struct LabResults {
    let trials: [Trial]
    let guided: [Trial]
    let speeds: [SpeedSample]

    init(trials: [Trial]) {
        self.trials = trials
        guided = trials.filter { $0.target != nil }
        speeds = SpeedSample.series(trials)
    }
    var keyScore: KeyScore {
        guided.reduce(into: KeyScore()) { score, trial in score.add(trial.keyScore) }
    }
    var misses: [String] {
        var seen = Set<String>()
        let missed = AttemptFilter.missed.rows(in: guided, newestFirst: false)
        let recovered = AttemptFilter.recovered.rows(in: guided, newestFirst: false)
        return (missed + recovered).compactMap { t in
            guard let w = t.target, seen.insert(w).inserted
            else { return nil }
            return w
        }
    }
    var missedKeys: [(String, Int)] {
        var counts = [String: Int]()
        for trial in guided {
            for key in trial.inputAnalysis.slips { counts[String(key), default: 0] += 1 }
        }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    }
    var wpm: String { speed(raw: false) }
    var rawWPM: String { speed(raw: true) }
    private func speed(raw: Bool) -> String {
        guard let last = speeds.last, last.seconds >= 1 else { return "—" }
        return String(Int((raw ? last.raw : last.wpm).rounded()))
    }
    func accuracy(_ first: Bool) -> String {
        let all = guided
        guard !all.isEmpty else { return "—" }
        return
            "\(Int((100 * Double(all.filter{first ? $0.firstHit==true:$0.finalHit==true}.count)/Double(all.count)).rounded()))%"
    }
    var elapsed: String {
        SpeedSample.time(speeds.last?.seconds ?? 0)
    }
}

// Analyze the intended key at the first divergence, not every letter
// erased during recovery. Control actions interrupt inter-key timing.
struct InputAnalysis {
    var mistakes = [Int: Character]()
    var hesitations = [Character]()
    var slips: [Character] { mistakes.keys.sorted().compactMap { mistakes[$0] } }
}
extension Trial {
    var inputAnalysis: InputAnalysis {
        var result = InputAnalysis()
        guard let target else { return result }
        let layout = hand ?? .right
        let expected = Array(Composer.keys(for: target.lowercased(), hand: layout))
        var previous: Int?
        for (position, step) in steps.enumerated() {
            guard step.key.count == 1, let key = step.key.lowercased().first, layout.handles(key),
                !step.raw.isEmpty
            else { previous = nil; continue }
            let index = step.raw.count - 1
            guard expected.indices.contains(index),
                step.raw.lowercased().dropLast().elementsEqual(expected.prefix(index))
            else { previous = nil; continue }
            if step.key.lowercased().first != expected[index] { result.mistakes[position] = expected[index] }
            if index > 0, let previous, (700...2500).contains(step.ms - previous) {
                result.hesitations.append(expected[index])
            }
            previous = step.ms
        }
        return result
    }
}

// Aggregate counts rather than averaging percentages across words.
struct KeyScore: Codable, Equatable {
    var correct = 0
    var total = 0
    var percent: Double? { total > 0 ? 100 * Double(correct) / Double(total) : nil }
    var label: String {
        guard let percent else { return "—" }
        return percent.formatted(.number.precision(.fractionLength(0...1))) + "%"
    }
    var help: String {
        guard total > 0 else { return "Type a guided exercise to measure keystroke accuracy." }
        return
            "\(correct) of \(total) keys correct. Wrong, extra, skipped and erased letters count as misses. Shortcuts and suggested endings are excluded."
    }
    mutating func add(_ other: KeyScore) {
        correct += other.correct
        total += other.total
    }
    // An insertion or omission costs one error without shifting every later key.
    static func distance(_ typed: [Character], _ expected: [Character]) -> Int {
        if typed == expected { return 0 }
        var previous = Array(0...expected.count)
        for (i, key) in typed.enumerated() {
            var row = [i + 1]
            for (j, target) in expected.enumerated() {
                row.append(min(row[j] + 1, previous[j + 1] + 1, previous[j] + (key == target ? 0 : 1)))
            }
            previous = row
        }
        return previous[expected.count]
    }
}
extension Trial {
    // Use the same physical key history for scoring and personal learning.
    var physicalInput: (keys: [Character], erased: [(Int, Character)]) {
        let layout = hand ?? .right
        var keys = [Character](), erased = [(Int, Character)]()
        var lastLength = 0
        for step in steps {
            if step.key.count == 1, let key = step.key.lowercased().first, layout.handles(key) {
                keys.append(key)
            } else if step.key == "⌫", step.raw.count < lastLength, let key = keys.popLast() {
                erased.append((keys.count, key))
            }
            lastLength = step.raw.count
        }
        return (keys, erased)
    }
    var keyScore: KeyScore {
        guard let target, let offHandKeys else { return KeyScore() }
        let layout = hand ?? .right
        let (retained, removed) = physicalInput
        let erased = removed.count
        // A whole-word prediction has no physical letters to grade.
        guard !retained.isEmpty else { return KeyScore(total: erased + offHandKeys) }
        var expected = Array(Composer.keys(for: target.lowercased(), hand: layout))
        if finalHit == true, expected.starts(with: retained) { expected = retained }
        let length = max(expected.count, retained.count)
        return KeyScore(
            correct: length - KeyScore.distance(retained, expected), total: length + erased + offHandKeys)
    }
}
