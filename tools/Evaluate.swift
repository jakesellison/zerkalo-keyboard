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
    let settings = try Settings.read()
    guard settings.learn else { print("Learning is off"); return }
    let folder = URL.applicationSupportDirectory.appending(
        path: "Zerkalo Lab/Tests", directoryHint: .isDirectory)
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
