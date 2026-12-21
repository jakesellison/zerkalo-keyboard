import Foundation

// Read-only chronological holdout. Run with --lab-test to suppress personal
// vocabulary, without launching a window or running a generative request.
private struct Score {
    var n = 0, baseline = 0, personal = 0, baselineFour = 0, personalFour = 0, gains = 0, losses = 0
    mutating func add(_ base: [String], _ learned: [String], target: String) {
        n += 1
        let before = base.first == target, after = learned.first == target
        if before { baseline += 1 }
        if after { personal += 1 }
        if base.contains(target) { baselineFour += 1 }
        if learned.contains(target) { personalFour += 1 }
        if before && !after { losses += 1 }
        if !before && after { gains += 1 }
    }
    func show(_ title: String) {
        print(
            title, "attempts", n, "first", baseline, "→", personal, "top four", baselineFour, "→", personalFour,
            "gains", gains, "losses", losses)
    }
}

func evaluatePractice() throws {
    if CommandLine.arguments.contains("--test-omissions") {
        testOmissions()
        return
    }
    let settings = try Settings.read()
    if CommandLine.arguments.contains("--regress-codex") {
        try replayCodexChoices(settings)
        return
    }
    let save = CommandLine.arguments.contains("--baseline")
    let compare = CommandLine.arguments.contains("--regress")
    let omissions = CommandLine.arguments.contains("--omissions")
    guard settings.learn else {
        print("Learning is off")
        if save || compare || omissions { exit(2) }
        return
    }
    let folder = URL.applicationSupportDirectory.appending(
        path: "Zerkalo Lab/Tests", directoryHint: .isDirectory)
    if omissions {
        try evaluateOmissions(folder: folder, after: settings.forgetPracticeBefore)
        return
    }
    if save || compare {
        let conservative = CommandLine.arguments.contains("--conservative")
        if compare && (conservative || CommandLine.arguments.contains("--context")) {
            let path = conservative ? "build/context/conservative.json" : "build/context/model.json"
            let model = try String(contentsOfFile: path, encoding: .utf8)
            for hand in TypingHand.allCases {
                let engine = Engine.forHand(hand)
                let words = try String(
                    contentsOf: Bundle.main.url(forResource: "words", withExtension: "txt")!, encoding: .utf8)
                guard
                    let table = engine.js.objectForKeyedSubscript("JSON")?.invokeMethod(
                        "parse", withArguments: [model]),
                    table.isObject, !table.isArray,
                    let decoder = engine.js.objectForKeyedSubscript("makeDecoder")?.call(withArguments: [
                        words, hand == .left, table,
                    ]),
                    decoder.isObject, engine.js.exception == nil
                else {
                    print("Could not load context model"); exit(2)
                }
                engine.decoder = decoder
            }
            print("Loaded experimental context model", model.utf8.count, "bytes")
        }
        try regression(folder: folder, after: settings.forgetPracticeBefore, save: save)
        return
    }
    let sessions = PracticeLearning.sessions(in: folder, after: settings.forgetPracticeBefore)
    guard sessions.count >= 3 else { print("Need at least three eligible tests"); return }
    let cutoff = sessions[sessions.count * 2 / 3].test!.completedAt
    let earlier = sessions.filter { $0.test!.completedAt < cutoff }
    let heldOut = sessions.filter { $0.test!.completedAt >= cutoff }
    guard !earlier.isEmpty else { print("Need tests with distinct completion times"); return }
    let profiles = PracticeLearning.profiles(from: earlier)
    let seen = Set(earlier.flatMap { $0.trials.compactMap { $0.target?.lowercased() } })
    print(
        "Training tests", earlier.count, "held out", heldOut.count, "active patterns",
        profiles.values.reduce(0) { $0 + $1.count })
    var all = Score(), novel = Score(), clean = Score(), skipped = 0
    for report in heldOut {
        var context = "", oneHand = false
        for trial in report.trials {
            let hand = trial.hand ?? .right
            defer {
                context = String((context + trial.chosen + " ").suffix(Composer.contextLimit))
                if trial.chosen != trial.raw { oneHand = true }
            }
            guard let target = trial.target?.lowercased(), trial.offHandKeys == 0,
                let commit = trial.steps.first(where: { ["Auto", "Space", "Return", "Esc"].contains($0.key) }),
                commit.key != "Esc", !commit.raw.isEmpty, !trial.raw.isEmpty,
                commit.raw.lowercased().allSatisfy(hand.handles)
            else { skipped += 1; continue }
            func choices(personal: Bool) -> [String] {
                var options = Settings()
                options.hand = hand
                options.practiceProfiles = personal ? profiles : nil
                var c = Composer(settings: options, prefix: context, oneHand: oneHand)
                for k in commit.raw { c.append(String(k)) }
                return c.readings.dropFirst(2).prefix(4).map { $0.lowercased() }
            }
            let a = choices(personal: false), b = choices(personal: true)
            all.add(a, b, target: target)
            if !seen.contains(target) { novel.add(a, b, target: target) }
            if commit.raw.lowercased() == Composer.keys(for: target, hand: hand) {
                clean.add(a, b, target: target)
            }
        }
    }
    all.show("All")
    novel.show("Words absent from training")
    clean.show("Exactly typed")
    print("Excluded", skipped)
}

// Both comparison modes replay the same physical steps. A separate observer
// can inspect intermediate suggestions without changing subsequent keys.
func replayFirst(
    _ trial: Trial, prefix: String, oneHand: Bool, profiles: [String: PracticeProfile]? = nil,
    excludeRecovery: Bool = false, observe: (Composer) -> Void = { _ in }
) -> (Composer, String, Bool)? {
    guard let goal = trial.target?.lowercased(), trial.offHandKeys ?? 0 == 0,
        let end = trial.steps.firstIndex(where: { ["Auto", "Space", "Return", "Esc"].contains($0.key) }
        ),
        trial.steps[end].key != "Esc", !trial.steps[end].raw.isEmpty
    else { return nil }
    let hand = trial.hand ?? .right
    var options = Settings()
    options.hand = hand
    options.useLearnedCorrections = profiles != nil
    options.practiceProfiles = profiles
    var c = Composer(settings: options, prefix: prefix, oneHand: oneHand)
    var valid = true, edited = false
    for step in trial.steps[..<end] {
        if step.key == "⌫", !c.raw.isEmpty {
            c.back(); c.restoreChoices(); edited = true
        } else if step.key.count == 1, let key = step.key.first, hand.handles(key) {
            c.append(step.key)
        } else if step.key == "⌘" || step.key == "⌥↓" || step.key.hasPrefix("Pick ") {
            // Measure the default and options before manual selection.
            continue
        } else {
            valid = false; break
        }
        if excludeRecovery { c.removeRecovery() }
        observe(c)
    }
    guard valid, !c.raw.isEmpty else { return nil }
    return (c, goal, edited)
}

// Freeze the end of the 40-session window so later tests cannot displace it.
struct Baseline: Codable {
    let through: Date
    let ranks: [String: Int]
}
private func regression(folder: URL, after cutoff: Date?, save: Bool) throws {
    let url = URL(fileURLWithPath: "build/practice-baseline.json")
    let baseline = save ? nil : try? JSONDecoder().decode(Baseline.self, from: Data(contentsOf: url))
    guard save || baseline?.ranks.isEmpty == false else {
        print("Create a baseline first with ./build-app.sh --baseline")
        exit(2)
    }
    let sessions = PracticeLearning.sessions(
        in: folder, after: cutoff, through: baseline?.through ?? .distantFuture)
    var ranks = [String: Int]()
    var skipped = 0, edits = 0, legacy = 0
    for report in sessions {
        var prefix = "", oneHand = false
        for trial in report.trials {
            defer {
                prefix = String((prefix + trial.chosen + " ").suffix(Composer.contextLimit))
                if trial.chosen != trial.raw { oneHand = true }
            }
            guard let (c, goal, edited) = replayFirst(trial, prefix: prefix, oneHand: oneHand)
            else { skipped += 1; continue }
            if edited { edits += 1 }
            if trial.offHandKeys == nil { legacy += 1 }
            let words = c.readings.dropFirst(2).prefix(4).map { $0.lowercased() }
            ranks[trial.id.uuidString] = words.firstIndex(of: goal).map { $0 + 1 } ?? 5
        }
    }
    print(
        "Sessions", sessions.count, "attempts", ranks.count, "edited", edits, "legacy", legacy, "excluded",
        skipped)
    guard let latest = sessions.last?.test?.completedAt, !ranks.isEmpty else {
        print("No eligible attempts"); exit(2)
    }
    guard let before = baseline?.ranks else {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(Baseline(through: latest, ranks: ranks)).write(to: url, options: .atomic)
        print(
            "Baseline saved. First", ranks.values.filter { $0 == 1 }.count, "top four",
            ranks.values.filter { $0 <= 4 }.count)
        return
    }
    let missing = before.keys.filter { ranks[$0] == nil }.count
    print("Missing baseline attempts", missing, "new attempts", ranks.count - before.count + missing)
    var failed = missing > 0
    for limit in [1, 4] {
        var gains = 0, losses = 0, hits = 0
        for (id, old) in before {
            guard let rank = ranks[id] else { continue }
            if old <= limit { hits += 1 }
            if old <= limit && rank > limit { losses += 1 }
            if old > limit && rank <= limit { gains += 1 }
        }
        print("Top", limit, hits, "→", hits + gains - losses, "gains", gains, "losses", losses)
        if losses > 0 { failed = true }
    }
    if failed { exit(1) }
}

// These are explicit choices, not verified targets. Reconstruct each distinct
// dictionary pair independently. Never infer a sentence from adjacent votes.
private func replayCodexChoices(_ settings: Settings) throws {
    guard let id = settings.rules.first(where: { $0.id == "com.openai.codex" })?.feedbackID else {
        print("No Codex learning sessions")
        return
    }
    let data = try ChoiceStore.shared.read(id)
    let words = try String(
        contentsOf: Bundle.main.url(forResource: "words", withExtension: "txt")!, encoding: .utf8)
    let vocabulary = [""] + words.split(separator: " ").prefix(10000).map(String.init)
    var cases = 0, first = 0, four = 0, skipped = 0
    for (key, count) in data.votes where count > 0 {
        let parts = key.components(separatedBy: ".")
        guard parts.count == 4, parts[1] == "v1", let hand = TypingHand(rawValue: parts[0]),
            let prior = Int(parts[2]), let chosen = Int(parts[3]), chosen > 0,
            vocabulary.indices.contains(prior), vocabulary.indices.contains(chosen)
        else { skipped += 1; continue }
        let prefix = prior == 0 ? "" : vocabulary[prior] + " "
        let target = vocabulary[chosen]
        let raw = Composer.keys(for: target, hand: hand)
        var options = Settings()
        options.hand = hand
        options.useLearnedCorrections = false
        var input = Composer(settings: options, prefix: prefix, oneHand: true)
        guard
            let pair = input.engine.decoder?.invokeMethod("voteID", withArguments: [prefix, raw, target])?
                .toString(),
            hand.rawValue + "." + pair == key
        else { skipped += 1; continue }
        for ch in raw { input.append(String(ch)) }
        cases += 1
        if input.final.lowercased() == target { first += 1 }
        if input.readings.dropFirst(2).prefix(4).contains(where: { $0.lowercased() == target }) { four += 1 }
    }
    print(
        "Codex sessions", data.sessions.count, "accepted", data.sessions.reduce(0) { $0 + $1.totals.accepted })
    print("Distinct explicit choices", cases, "default matches", first, "top four", four, "skipped", skipped)
    print("Reconstructed keys, at most one prior word, assistance off. Separate from guided accuracy.")
}
