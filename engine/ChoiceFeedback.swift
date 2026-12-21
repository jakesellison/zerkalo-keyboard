import Foundation

// This data is produced by Zerkalo's own candidate UI. No input event,
// document, draft, literal key or custom vocabulary enters a session row.
struct ChoiceTrace: Codable, Identifiable, Equatable {
    enum Action: String, Codable {
        case reveal, cycle, click, space, punctuation, reopen, undo, original, revise, commit, prediction
    }
    struct Step: Codable, Equatable {
        var action: Action
        var ms: Int
        var rank: Int?
    }
    var id = UUID()
    var hand: TypingHand
    var steps = [Step]()
    // Optional fields retain compatibility with earlier on-device sessions.
    enum Resolution: String, Codable { case replaced, kept, deleted, dictionary, ended }
    var resolution: Resolution?
    var wasReopened: Bool?
    var options = 0
    var cycles = 0
    var elapsedMS = 0
    var hour = ChoiceData.hour
    var group: [String] = []
    var finished = false
    var changed = false
    var revisited: Bool { wasReopened == true || steps.contains { $0.action == .reopen || $0.action == .undo } }

}
// Decode existing sessions until their final 24-hour metadata window expires.
struct LegacyReviewEvent: Codable, Identifiable, Equatable {
    enum Outcome: String, Codable {
        case preview, applied, unverified, undone, unchanged, noProposal, cancelled
        case incomplete, unsupported, editorChanged, disabled, dash
    }
    enum Change: String, Codable {
        case spelling, capitalization, punctuation, apostrophe, manualChoice, completion, defaultChoice
    }
    enum Apostrophe: String, Codable { case typed, automatic, both }
    enum Check: String, Codable { case caret, composing, trailingText, unreadable, differentText }
    var check: Check?
    var rolling: Bool?
    var id = UUID()
    var hour = ChoiceData.hour
    var outcome: Outcome
    var changes: [Change] = []
    var apostrophe: Apostrophe?
    var elapsedMS: Int?
}

struct ChoiceSession: Codable, Identifiable, Equatable {
    let id: UUID
    let started: Date
    var totals = Totals()
    var recent = [ChoiceTrace]()
    var reviews: [LegacyReviewEvent]?
    var votes = [String: Int]()
    // A quick, explicit correction contributes one extra point, never an
    // extra visible choice. One correction alone cannot reach threshold.
    var correctionVotes: [String: Int]?
    var typicalMS: Double? {
        let times = recent.compactMap { row -> Int? in
            guard row.finished, row.steps.last?.action != .prediction,
                row.elapsedMS > 0, row.elapsedMS <= 10000
            else { return nil }
            return row.elapsedMS
        }.sorted()
        guard !times.isEmpty else { return nil }
        return (Double(times[(times.count - 1) / 2]) + Double(times[times.count / 2])) / 2
    }

    struct Totals: Codable, Equatable {
        var accepted = 0, changed = 0, cycles = 0, revisited = 0, elapsedMS = 0
        var predictions: Int?
        mutating func adjust(_ trace: ChoiceTrace, by n: Int) {
            if trace.finished {
                accepted += n
                if trace.changed { changed += n }
                if trace.steps.last?.action == .prediction {
                    predictions = (predictions ?? 0) + n
                } else {
                    elapsedMS += trace.elapsedMS * n
                }
            }
            cycles += trace.cycles * n
            if trace.revisited { revisited += n }
        }
    }
    mutating func record(_ row: ChoiceTrace, replacing old: ChoiceTrace?) {
        if let old { totals.adjust(old, by: -1) }
        totals.adjust(row, by: 1)
        recent.removeAll { $0.id == row.id }
        recent.insert(row, at: 0)
        if recent.count > 100 { recent.removeLast() }
    }

    mutating func vote(
        _ id: String?, replacing old: String?, correction: Bool = false, replacingCorrection: Bool? = nil
    ) {
        var extra = correctionVotes ?? [:]
        if let old, replacingCorrection != false, let count = extra[old] {
            if count <= 1 { extra.removeValue(forKey: old) } else { extra[old] = count - 1 }
        }
        if let id, correction { extra[id, default: 0] += 1 }
        correctionVotes = extra.isEmpty ? nil : extra
        if let old, let existing = votes[old] {
            if existing <= 1 { votes.removeValue(forKey: old) } else { votes[old] = existing - 1 }
        }
        if let id { votes[id, default: 0] += 1 }
    }
}

struct ChoiceData: Codable, Equatable {
    static var hour: Int { Int(Date().timeIntervalSince1970 / 3600) }
    var sessions = [ChoiceSession]()
    mutating func prune(now: Int = hour) {
        sessions.removeAll { now - Int($0.started.timeIntervalSince1970 / 3600) >= 720 }
        for i in sessions.indices {
            sessions[i].recent.removeAll { !(0..<24).contains(now - $0.hour) }
            sessions[i].reviews?.removeAll { !(0..<24).contains(now - $0.hour) }
        }
    }
    mutating func update(_ rule: AppRule, _ edit: (inout ChoiceSession) -> Void) {
        guard rule.isLearning, let id = rule.learningSession, let start = rule.learningStarted else { return }
        if !sessions.contains(where: { $0.id == id }) {
            sessions.insert(ChoiceSession(id: id, started: start), at: 0)
        }
        if let i = sessions.firstIndex(where: { $0.id == id }) { edit(&sessions[i]) }
    }
    var votes: [String: Int] {
        sessions.reduce(into: [:]) { result, run in
            for (name, count) in run.votes { result[name, default: 0] += count }
        }
    }
    func apply(to settings: inout Settings) {
        guard settings.useLearnedCorrections else { return }
        let key = settings.typingHand.rawValue, prefix = key + "."
        var counts = settings.practiceCounts ?? [:]
        var hand = counts[key] ?? PracticeCounts()
        var choices = hand.readingVotes ?? [:]
        for (name, value) in votes where name.hasPrefix(prefix) {
            let extra = sessions.reduce(0) { $0 + ($1.correctionVotes?[name] ?? 0) }
            choices[String(name.dropFirst(prefix.count)), default: 0] += value + min(value, extra)
        }
        guard !choices.isEmpty else { return }
        hand.readingVotes = choices
        counts[key] = hand
        settings.practiceCounts = counts
    }
}

struct ChoiceStore {
    var settingsURL = Settings.file
    static let shared = ChoiceStore()
    static let work = DispatchQueue(label: "studio.redducks.zerkalo.choice-data", qos: .utility)
    func file(_ id: UUID) -> URL {
        settingsURL.deletingLastPathComponent().appending(path: "Choices/" + id.uuidString + ".json")
    }
    func read(_ id: UUID) throws -> ChoiceData {
        do {
            var result = try JSONDecoder().decode(ChoiceData.self, from: Data(contentsOf: file(id)))
            result.prune()
            return result
        } catch CocoaError.fileReadNoSuchFile { return ChoiceData() }
    }
    // App controls and input method have separate processes. Recheck consent
    // inside the coordinated write, including after a reset or rule deletion.
    func change(_ id: UUID, _ edit: (inout ChoiceData, AppRule?) -> Void) throws {
        let url = file(id)
        let fm = FileManager.default
        try fm.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        var coordinatorError: NSError?, writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinatorError) {
            dest in
            do {
                let settings = try Settings.read(from: settingsURL)
                let rule = settings.rules.first { $0.feedbackID == id }
                var data = try read(id)
                edit(&data, rule)
                if rule == nil || data == ChoiceData() {
                    if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                } else {
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.sortedKeys]
                    try encoder.encode(data).write(to: dest, options: .atomic)
                    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dest.path)
                }
            } catch { writeError = error }
        }
        if let error = coordinatorError ?? writeError as NSError? { throw error }
    }
    func maintain(_ settings: Settings) {
        for id in settings.rules.compactMap(\.feedbackID)
        where FileManager.default.fileExists(atPath: file(id).path) {
            try? change(id) { _, _ in }
        }
    }
}
