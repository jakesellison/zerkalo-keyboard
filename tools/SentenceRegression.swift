import Foundation
import FoundationModels

// Counterfactual defaults, not a transcript of what the user sent. Reuse
// replayFirst's cohort and reconstruct period boundaries for unpunctuated tests.
// In the paired replay only the scorer sees the targets. Clean passages
// are evaluated separately as negative controls.
private struct ReviewScore {
    var total = 0, hits = 0, prior = 0, revised = 0, gains = 0, losses = 0, other = 0
    var reviewed = 0, eligible = 0, changedPrompts = 0, candidates = 0, reachable = 0
    var direct = 0
    var accepted = [0, 0], attempts = [0, 0], times = [[Double](), [Double]()]

    mutating func measure(_ plan: SentencePlan, arm: Int) async -> String {
        guard plan.needsModel else { return plan.rules }
        attempts[arm] += 1
        let start = ProcessInfo.processInfo.systemUptime
        let answer = await plan.reviewed()
        times[arm].append((ProcessInfo.processInfo.systemUptime - start) * 1000)
        if let answer { accepted[arm] += 1; return answer }
        return plan.rules
    }

    mutating func compare(_ words: [String], targets: [String?], settings: Settings) async {
        var text = words.joined(separator: " ")
        text = text.prefix(1).uppercased() + text.dropFirst() + "."
        let locked = Set(targets.indices.filter { targets[$0] == nil })
        let engine = Engine.forHand(settings.typingHand)
        let before = SentencePlan(
            text, locked: locked, settings: settings, engine: engine, previousVersion: true)
        let after = SentencePlan(text, locked: locked, settings: settings, engine: engine)
        var a = words, b = words
        func spellings(_ output: String) -> [String] {
            output.dropLast().components(separatedBy: " ").map {
                ($0.last == "," ? String($0.dropLast()) : $0).lowercased()
            }
        }
        if let before, let after {
            reviewed += 1
            eligible += targets.compactMap { $0 }.count
            a = spellings(await measure(before, arm: 0))
            b = spellings(await measure(after, arm: 1))
            if after.tokens.contains(where: { !$0.mirrors.isEmpty }) { changedPrompts += 1 }
            for i in words.indices where !after.tokens[i].mirrors.isEmpty {
                candidates += 1
                if let target = targets[i], words[i] != target,
                    after.tokens[i].mirrors.contains(where: { $0.lowercased() == target })
                {
                    reachable += 1
                }
            }
        }
        for i in words.indices {
            guard let target = targets[i] else { continue }
            total += 1
            if words[i].lowercased() == target { hits += 1 }
            if a[i] == target { prior += 1 }
            if b[i] == target { revised += 1 }
            if a[i] != b[i] {
                if b[i] == target {
                    gains += 1
                    if after?.tokens[i].mirrors.isEmpty == false { direct += 1 }
                } else if a[i] == target {
                    losses += 1
                } else {
                    other += 1
                }
            }
        }
    }
}

@MainActor func evaluateSentences() async throws {
    let prefs = try Settings.read()
    guard prefs.learn, case .available = SystemLanguageModel.default.availability else {
        print("Requires Practice learning and an available on-device model"); exit(2)
    }
    let baseline = try JSONDecoder().decode(
        Baseline.self, from: Data(contentsOf: URL(fileURLWithPath: "build/practice-baseline.json")))
    let reports = PracticeLearning.sessions(
        in: URL.applicationSupportDirectory.appending(path: "Zerkalo Lab/Tests", directoryHint: .isDirectory),
        after: prefs.forgetPracticeBefore, through: baseline.through)
    var settings = Settings()
    settings.caps = .strong
    settings.typos = .strong
    settings.punctuation = .strong
    settings.useLearnedCorrections = false
    var score = ReviewScore(), controls = ReviewScore(), ids = Set<String>(), chunks = 0
    for report in reports {
        var prefix = "", oneHand = false
        var words = [String](), targets = [String?]()
        settings.hand = report.trials.first?.hand ?? .right
        for trial in report.trials {
            if let (composer, goal, _) = replayFirst(trial, prefix: prefix, oneHand: oneHand) {
                ids.insert(trial.id.uuidString)
                words.append(composer.readings.dropFirst(2).first?.lowercased() ?? composer.raw.lowercased())
                targets.append(goal)
            } else {
                words.append(trial.chosen.lowercased())
                targets.append(nil)
            }
            prefix = String((prefix + trial.chosen + " ").suffix(Composer.contextLimit))
            if trial.chosen != trial.raw { oneHand = true }
        }
        // One simulated period per passage. Split long passages into equal
        // chunks so a final single word never gets its own review.
        let count = max(1, (words.count + 23) / 24)
        for i in 0..<count {
            let range = (i * words.count / count)..<((i + 1) * words.count / count)
            await score.compare(Array(words[range]), targets: Array(targets[range]), settings: settings)
            let clean = report.trials[range].compactMap { $0.target?.lowercased() }
            guard clean.count == range.count else { print("Missing control"); exit(2) }
            await controls.compare(clean, targets: clean.map(Optional.some), settings: settings)
            chunks += 1
        }
    }
    guard ids == Set(baseline.ranks.keys), score.total == ids.count else { print("Cohort mismatch"); exit(2) }
    print(
        "Sessions", reports.count, "chunks", chunks, "eligible", score.reviewed, "reviewed words",
        score.eligible, "of", score.total)
    print(
        "First choices", score.hits, "old Strong", score.prior, "new Strong", score.revised, "gains",
        score.gains, "losses", score.losses, "wrong to wrong", score.other)
    print("Mirror gains", score.direct, "other gains", score.gains - score.direct)
    print(
        "Clean controls", controls.eligible, "of", controls.total, "prior incorrect",
        controls.total - controls.prior, "new incorrect", controls.total - controls.revised, "new losses",
        controls.losses)
    print(
        "Chunks with mirrors", score.changedPrompts, "candidate words", score.candidates,
        "correct alternatives available", score.reachable)
    for i in 0..<2 where !score.times[i].isEmpty {
        let times = score.times[i].sorted()
        print(
            i == 0 ? "Original" : "Updated", "validated", score.accepted[i], "of", score.attempts[i],
            "median ms", Int(times[times.count / 2]))
    }
    if score.losses > 0 || controls.losses > 0 { exit(1) }
}
