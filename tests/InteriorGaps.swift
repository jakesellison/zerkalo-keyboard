import Foundation

func testOmissions() {
    precondition(InteriorGaps.gap("bcd", in: "abcd") == nil)
    precondition(InteriorGaps.gap("abc", in: "abcd") == nil)
    precondition(InteriorGaps.gap("abc", in: "abbc") == nil)
    precondition(InteriorGaps.gap("ab", in: "abcd") == nil)
    for hand in TypingHand.allCases {
        let word = "planet"
        let keys = Composer.keys(for: word, hand: hand)
        let input = String(keys.prefix(2) + keys.dropFirst(3))
        precondition(InteriorGaps.gap(input, in: keys) == Array(keys)[2])
        var model = InteriorGaps(hand: hand, words: [word])
        var c = Composer()
        c.settings.hand = hand
        c.raw = input
        c.readings = [input, input, input]
        precondition(model.candidate(c, policy: .dictionary) == word)
        precondition(model.candidate(c, policy: .learned) == nil)
        func step(_ key: String, _ raw: String) -> Stroke {
            Stroke(
                ms: 0, key: key, raw: raw, preview: "", suggestion: "", alternatives: [], confidence: "",
                reason: "")
        }
        let typed = input.enumerated().map { step(String($0.element), String(input.prefix($0.offset + 1))) }
        var trial = Trial(
            target: word, raw: input, guess: input, chosen: input, confidence: "", reason: "",
            steps: typed + [step("Space", input)], duration: 1, hand: hand, offHandKeys: 1)
        model.train(trial)
        precondition(model.candidate(c, policy: .learned) == nil)
        trial.offHandKeys = 0
        trial.steps.insert(step("⌫", String(input.prefix(1))), at: 1)
        model.train(trial)
        precondition(model.candidate(c, policy: .learned) == nil)
        trial.steps = [typed[0], step("⌫", "")] + typed + [step("Space", input)]
        model.train(trial)
        precondition(model.candidate(c, policy: .learned) == word)
        var transfer = InteriorGaps(hand: hand, words: ["branch"])
        transfer.train(trial)
        var other = c
        other.raw = Composer.keys(for: "brnch", hand: hand)
        other.readings = [other.raw, other.raw, other.raw]
        precondition(transfer.candidate(other, policy: .learned) == "branch")
        c.normal = true
        precondition(model.candidate(c, policy: .learned) == nil)
        c.normal = false
        c.readings += ["first", "second", "third"]
        precondition(model.candidate(c, policy: .combined) == nil)
    }
    print("Verified internal gaps, repeats, both hands, transfer, clean restarts, mixed input and full panels.")
}
