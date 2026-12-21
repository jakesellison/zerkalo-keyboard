import Foundation

// Private experiment only. A missing physical key may correspond to either
// letter on that key. Repeated keys and first/last keys are separate problems.
struct InteriorGaps {
    let hand: TypingHand
    struct Candidate {
        let word: String
        let rank: Int
        let key: Character
    }
    enum Policy: String, CaseIterable {
        case learned, dictionary, combined
    }
    private var index = [String: [Candidate]]()
    private var protected = Set<String>()
    private var ranks = [String: Int]()
    private var exposure = [Character: Int]()
    private var misses = [Character: Int]()

    static func positions(_ keys: [Character]) -> [Int] {
        guard keys.count >= 3 else { return [] }
        return (1..<(keys.count - 1)).filter {
            keys[$0] != keys[$0 - 1] && keys[$0] != keys[$0 + 1]
        }
    }
    static func gap(_ input: String, in expected: String) -> Character? {
        guard input.count + 1 == expected.count else { return nil }
        let keys = Array(expected)
        for i in positions(keys) where (keys[..<i] + keys[(i + 1)...]).elementsEqual(input) {
            return keys[i]
        }
        return nil
    }

    init(hand: TypingHand, words: [String]) {
        self.hand = hand
        for (offset, word) in words.prefix(10000).enumerated() {
            ranks[word] = offset + 1
            let full = Composer.keys(for: word, hand: hand)
            if offset < 3000 { protected.insert(full) }
            guard (5...15).contains(full.count) else { continue }
            let keys = Array(full)
            for i in Self.positions(keys) {
                let raw = String(keys[..<i] + keys[(i + 1)...])
                index[raw, default: []].append(Candidate(word: word, rank: offset + 1, key: keys[i]))
            }
        }
    }

    mutating func train(_ trial: Trial) {
        guard (trial.hand ?? .right) == hand, trial.offHandKeys == 0,
            let word = trial.target?.lowercased(), (4...15).contains(word.count),
            word.allSatisfy({ $0.isASCII && $0.isLetter }),
            let end = trial.steps.firstIndex(where: { ["Space", "Auto", "Esc", "Return"].contains($0.key) }),
            trial.steps[end].key != "Esc"
        else { return }
        // A fully erased false start leaves no ambiguous physical keys.
        // Still exclude partial rewrites, completions and manual picks.
        let before = trial.steps[..<end]
        let start = before.lastIndex { $0.key == "⌫" && $0.raw.isEmpty }.map { $0 + 1 } ?? 0
        let steps = before[start...]
        guard !steps.isEmpty, steps.allSatisfy({ $0.key.count == 1 && hand.handles($0.key.first!) }) else {
            return
        }
        let input = steps.map(\.key).joined()
        guard input == trial.steps[end].raw else { return }
        let expected = Composer.keys(for: word, hand: hand)
        if let key = Self.gap(input, in: expected) {
            misses[key, default: 0] += 1
        } else if input != expected {
            return
        }
        let keys = Array(expected)
        for i in Self.positions(keys) { exposure[keys[i], default: 0] += 1 }
    }

    func candidate(_ c: Composer, policy: Policy) -> String? {
        guard c.settings.typingHand == hand, !c.normal, !c.literal, !c.hasTerminator,
            !c.editingInitial || c.physicalKeys(c.shown.filter { $0 != "'" && $0 != "’" }) == c.raw,
            c.choice == nil, c.shiftedKeys.isEmpty,
            c.raw.last?.isLetter == true, !protected.contains(c.raw), c.readings.count < 6,
            c.readings.count >= 3,
            let matches = index[c.raw]
        else { return nil }
        // Shrink sparse personal rates toward one missed key in 100.
        // Compare against the same ranking with that prior alone.
        var best: Candidate?, score = 0.0, runnerUp = 0.0
        for match in matches {
            let count = misses[match.key, default: 0]
            if policy == .learned && count == 0 { continue }
            let rate =
                policy == .dictionary ? 0.01 : Double(count + 1) / Double(exposure[match.key, default: 0] + 100)
            let value = rate / sqrt(Double(match.rank))
            if value > score {
                runnerUp = score; score = value; best = match
            } else {
                runnerUp = max(value, runnerUp)
            }
        }
        guard let best, score >= 2 * runnerUp, best.rank <= 3000,
            !c.readings.dropFirst(2).contains(best.word)
        else { return nil }
        if let current = ranks[c.final.lowercased()], current < 8 * best.rank { return nil }
        return best.word
    }
}

private struct GapMetrics {
    var attempts = 0, first = 0, four = 0, gains = 0, losses = 0
    var offers = 0, cleanOffers = 0, prefixOffers = 0, gaps = 0, covered = 0, novelGains = 0
    var wrongOffers = 0, extraPanels = 0, defaultLosses = 0
    mutating func record(_ c: Composer, goal: String, extra: String?, earlierOffer: Bool, novel: Bool) {
        let base = c.readings.dropFirst(2).prefix(4).map { $0.lowercased() }
        let exact = c.physicalKeys(goal)
        attempts += 1
        if earlierOffer { prefixOffers += 1 }
        if base.first == goal { first += 1 }
        if base.contains(goal) { four += 1 }
        if InteriorGaps.gap(c.raw, in: exact) != nil {
            gaps += 1
            if base.contains(goal) { covered += 1 }
        }
        guard let extra else { return }
        offers += 1
        if extra != goal { wrongOffers += 1 }
        if c.final.lowercased() == goal { defaultLosses += 1 }
        if c.presentation != .full || c.suggestions == nil { extraPanels += 1 }
        if c.raw == exact { cleanOffers += 1 }
        // Overlay only after composition. Keep Space unchanged and put the
        // extra choice second, preserving the literal on the first page.
        var draft = c
        draft.readings.insert(extra, at: 3)
        draft.includeOriginal()
        let next = draft.readings.dropFirst(2).prefix(4).map { $0.lowercased() }
        precondition(draft.final == c.final && next.first == base.first && Set(base).isSubset(of: next))
        if next.contains(goal) && !base.contains(goal) {
            gains += 1
            if novel { novelGains += 1 }
        }
        if base.contains(goal) && !next.contains(goal) { losses += 1 }
    }
    func show(_ title: String) {
        print(
            title, "attempts", attempts, "first", first, "top4", four, "→", four + gains - losses,
            "gains", gains, "novel", novelGains, "losses", losses, "offers", offers, "on exact", cleanOffers,
            "wrong", wrongOffers, "needs expansion", extraPanels, "earlier offers", prefixOffers,
            "losses if auto", defaultLosses,
            "base gap coverage", covered, "of", gaps)
    }
}

func evaluateOmissions(folder: URL, after cutoff: Date?) throws {
    let url = URL(fileURLWithPath: "build/practice-baseline.json")
    guard let baseline = try? JSONDecoder().decode(Baseline.self, from: Data(contentsOf: url)),
        !baseline.ranks.isEmpty
    else {
        print("Create a baseline first with ./build-app.sh --baseline"); exit(2)
    }
    let frozen = PracticeLearning.sessions(in: folder, after: cutoff, through: baseline.through)
    let frozenIDs = Set(frozen.flatMap { $0.trials.map(\.id) })
    let recent = PracticeLearning.sessions(in: folder, after: cutoff).filter {
        $0.test!.completedAt > baseline.through && frozenIDs.isDisjoint(with: $0.trials.map(\.id))
    }
    let words = try String(
        contentsOf: Bundle.main.url(forResource: "words", withExtension: "txt")!, encoding: .utf8
    )
    .split(separator: " ").prefix(10000).map(String.init)
    let empty = Dictionary(
        uniqueKeysWithValues: TypingHand.allCases.map { ($0, InteriorGaps(hand: $0, words: words)) })
    let sessions = frozen + recent
    let batches = Dictionary(grouping: sessions) { $0.test!.completedAt }
    for personal in [false, true] {
        var models = empty, previous = [Report](), seen = Set<String>(), ids = Set<String>()
        var scores = [String: GapMetrics]()
        var compared = 0
        for time in batches.keys.sorted() {
            let batch = batches[time]!
            let profiles = personal ? PracticeLearning.profiles(from: Array(previous.suffix(40))) : nil
            let label = time <= baseline.through ? "Frozen" : "Later"
            for report in batch {
                var prefix = "", oneHand = false
                for trial in report.trials {
                    defer {
                        prefix = String((prefix + trial.chosen + " ").suffix(Composer.contextLimit))
                        if trial.chosen != trial.raw { oneHand = true }
                    }
                    let model = models[trial.hand ?? .right]!
                    var drafts = [Composer]()
                    guard
                        let (c, goal, _) = replayFirst(
                            trial, prefix: prefix, oneHand: oneHand, profiles: profiles,
                            excludeRecovery: true, observe: { drafts.append($0) })
                    else { continue }
                    // Verify the real keyboard against the independent dictionary
                    // implementation, including partial drafts and edited words.
                    var live = [Composer]()
                    guard
                        replayFirst(
                            trial, prefix: prefix, oneHand: oneHand, profiles: profiles,
                            observe: { live.append($0) }) != nil, live.count == drafts.count
                    else { print("Recovery changed replay eligibility"); exit(1) }
                    for (control, actual) in zip(drafts, live) {
                        var expected = control.readings
                        if let word = model.candidate(control, policy: .dictionary) {
                            expected.insert(word, at: 3)
                        }
                        guard expected == actual.readings, control.final == actual.final,
                            control.shown == actual.shown
                        else {
                            print("Recovery changed the default, preview or expected choices"); exit(1)
                        }
                        compared += 1
                    }
                    if time <= baseline.through { ids.insert(trial.id.uuidString) }
                    for policy in InteriorGaps.Policy.allCases {
                        let extra = model.candidate(c, policy: policy)
                        let earlier = drafts.dropLast().contains { model.candidate($0, policy: policy) != nil }
                        scores[label + " " + policy.rawValue, default: GapMetrics()].record(
                            c, goal: goal, extra: extra, earlierOffer: earlier, novel: !seen.contains(goal))
                    }
                }
            }
            // Never learn from another word in the current test or a tied timestamp.
            for report in batch {
                for trial in report.trials {
                    models[trial.hand ?? .right]!.train(trial)
                    if let goal = trial.target { seen.insert(goal.lowercased()) }
                }
            }
            previous += batch
        }
        guard !ids.isEmpty, ids == Set(baseline.ranks.keys) else { print("Frozen cohort changed"); exit(2) }
        print("Verified Space, preview and recovery choices on", compared, "drafts")
        print("Existing assistance", personal, "frozen tests", frozen.count, "later tests", recent.count)
        for label in scores.keys.sorted() { scores[label]!.show(label) }
    }
}
