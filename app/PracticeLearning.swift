import Foundation

// Rebuild from a bounded History window so improved technique eventually
// retires a rule. Only verified guided tests enter this window.
enum PracticeLearning {
    struct Evidence {
        var counts = [String: Int]()
        var runs = [String: Int]()
        var totals = [String: Int]()
        var skipped = [String: Int]()
        var skipRuns = [String: Int]()
        var attempts = [String: Int]()
        var candidates = [String: String]()
        var ambiguous = Set<String>()
        var repeatRuns = 0, repeatCount = 0
        mutating func add(_ session: Report, hand: TypingHand) {
            var seen = Set<String>(), seenSkips = Set<String>()
            var missedRepeat = false
            for trial in session.trials {
                guard let word = trial.target?.lowercased(), trial.offHandKeys ?? 0 == 0,
                    !word.isEmpty, word.count <= 24, word.allSatisfy({ $0.isASCII && $0.isLetter })
                else { continue }
                let raw = trial.raw.lowercased()
                guard !raw.isEmpty, raw.allSatisfy(hand.handles) else { continue }
                let goal = Composer.keys(for: word, hand: hand)
                attempts[word, default: 0] += 1
                if PracticeSlip.missingRepeat(
                    typed: Array(raw), expected: Array(goal), accepted: trial.finalHit == true)
                {
                    repeatCount += 1
                    missedRepeat = true
                }
                if raw.count >= 4, goal.dropFirst() == raw[...] {
                    if let prior = candidates[raw], prior != word { ambiguous.insert(raw) }
                    candidates[raw] = word
                    skipped[raw, default: 0] += 1
                    seenSkips.insert(raw)
                }
                guard raw.count == word.count, zip(raw, goal).filter({ $0 != $1 }).count <= 1 else { continue }
                for ((letter, key), expected) in zip(zip(word, raw), goal) {
                    let token = String(letter) + String(key)
                    totals[String(letter), default: 0] += 1
                    if expected != key {
                        counts[token, default: 0] += 1
                        seen.insert(token)
                    }
                }
            }
            if missedRepeat { repeatRuns += 1 }
            for token in seen { runs[token, default: 0] += 1 }
            for raw in seenSkips { skipRuns[raw, default: 0] += 1 }
        }
        var profile: PracticeProfile {
            var result = PracticeProfile()
            result.missedRepeats = repeatRuns >= 2
            for (token, n) in counts where runs[token, default: 0] >= 2 {
                let weight = Double(n) / Double(totals[String(token.prefix(1)), default: 0] + 4)
                if weight >= 0.1 { result.substitutions[token] = weight }
            }
            for (raw, word) in candidates where !ambiguous.contains(raw) && skipRuns[raw, default: 0] >= 3 {
                if skipped[raw, default: 0] * 4 >= attempts[word, default: 0] { result.omissions[raw] = word }
            }
            return result
        }
    }
    static func profiles(in folder: URL, after cutoff: Date?) -> [String: PracticeProfile] {
        profiles(from: sessions(in: folder, after: cutoff))
    }
    static func sessions(in folder: URL, after cutoff: Date?, through latest: Date = .distantFuture) -> [Report]
    {
        var selected = [Report](), seen = Set<UUID>()
        for file in SavedTest.files(in: folder) {
            guard let header = SavedTest.header(file), header.learn, header.completedAt <= latest,
                header.completedAt > (cutoff ?? .distantPast),
                let session = SavedTest.read(file), let test = session.test, test.learn,
                test.completedAt > (cutoff ?? .distantPast),
                let first = session.trials.first
            else { continue }
            let hand = first.hand ?? .right
            let words = test.passage.lowercased().split(separator: " ").map(String.init)
            let ids = Set(session.trials.map(\.id))
            guard ids.count == session.trials.count, seen.isDisjoint(with: ids),
                words.count == session.trials.count,
                zip(words, session.trials).allSatisfy({ word, t in
                    word == t.target?.lowercased() && (t.hand ?? .right) == hand
                })
            else { continue }
            seen.formUnion(ids)
            selected.append(session)
            if selected.count == 40 { break }
        }
        return selected.sorted { $0.test!.completedAt < $1.test!.completedAt }
    }
    static func profiles(from sessions: [Report]) -> [String: PracticeProfile] {
        evidence(from: sessions).mapValues(\.profile).filter { $0.value.count > 0 }
    }
    static func evidence(from sessions: [Report]) -> [String: Evidence] {
        var evidence = [String: Evidence]()
        for session in sessions {
            let hand = session.trials.first?.hand ?? .right
            evidence[hand.rawValue, default: Evidence()].add(session, hand: hand)
        }
        return evidence
    }
}

// Only the app produces these updates. A trial can contribute at most once,
// and its contribution can be removed when the user reopens or relabels it.
enum PracticeSlip: Equatable {
    case substitution(String)
    case missedRepeat
    case reading(String)

    static func detect(_ trial: Trial, selected: Bool, prefix: String? = nil) -> Self? {
        let hand = trial.hand ?? .right
        let word = (trial.target ?? trial.chosen).lowercased()
        let raw = trial.raw.lowercased()
        guard trial.offHandKeys == 0, !raw.isEmpty, raw.allSatisfy(hand.handles),
            (3...24).contains(word.count), word.allSatisfy({ $0.isASCII && $0.isLetter }),
            trial.steps.last?.key != "Esc"
        else { return nil }
        let expected = Array(Composer.keys(for: word, hand: hand))
        // Reconstruct physical letters. A preview, prediction or reopened
        // completion can change the composer's raw keys without typing them.
        let (typed, erased) = trial.physicalInput
        guard typed.elementsEqual(raw) else { return nil }
        if trial.target == nil {
            guard
                Engine.forHand(hand).decoder?.invokeMethod("knownWord", withArguments: [word])?.toBool() == true
            else { return nil }
            // A single deleted and replaced letter is direct evidence even
            // when the final word needed no suggestion.
            if typed == expected, erased.count == 1, let (i, key) = erased.first,
                expected.indices.contains(i), key != expected[i]
            {
                return .substitution(String(Array(word)[i]) + String(key))
            }
            // Only an explicit choice between exact readings counts. The
            // default, predictions and Guided prompts must never vote.
            if selected, typed == expected, erased.isEmpty, let prefix,
                let id = Engine.forHand(hand).decoder?.invokeMethod(
                    "voteID", withArguments: [prefix, raw, word])?.toString(),
                !id.isEmpty
            {
                return .reading(id)
            }
            guard selected, raw != word else { return nil }
        }
        if typed.count == expected.count {
            let differences = typed.indices.filter { typed[$0] != expected[$0] }
            guard differences.count == 1, let i = differences.first else { return nil }
            return .substitution(String(Array(word)[i]) + String(typed[i]))
        }
        return missingRepeat(typed: typed, expected: expected, accepted: trial.finalHit != false)
            ? .missedRepeat : nil
    }

    static func missingRepeat(typed: [Character], expected: [Character], accepted: Bool = true) -> Bool {
        // A shorter prefix may simply be a requested completion.
        guard typed.count + 1 == expected.count, (!accepted || !expected.starts(with: typed)) else {
            return false
        }
        for i in 1..<expected.count where expected[i] == expected[i - 1] {
            if (expected.prefix(i) + expected.dropFirst(i + 1)).elementsEqual(typed) { return true }
        }
        return false
    }

    func adjust(_ stats: inout PracticeCounts, by delta: Int) {
        switch self {
        case .reading(let id):
            var votes = stats.readingVotes ?? [:]
            let count = votes[id, default: 0] + delta
            votes[id] = count > 0 ? count : nil
            stats.readingVotes = votes.isEmpty ? nil : votes
        case .missedRepeat: stats.repeats = max(0, stats.repeats + delta)
        case .substitution(let pair):
            let count = stats.substitutions[pair, default: 0] + delta
            stats.substitutions[pair] = count > 0 ? count : nil
        }
    }
}
