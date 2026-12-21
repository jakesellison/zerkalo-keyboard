import Cocoa
import InputMethodKit
import Carbon

// One small snapshot follows a suggestion through the existing undo window.
// Counts are reversible, so cycling three times never creates three votes.
struct ChoiceAttempt {
    var trace: ChoiceTrace
    var started = ProcessInfo.processInfo.systemUptime
    var recorded: ChoiceTrace?
    var vote: String?
    var selected = false
    var weighted = false
    var quickRetry = false
    // Compared only while this draft is marked. Never serialized.
    var reopenedWord: String?
    var elapsed: Int { min(3600000, max(0, Int((ProcessInfo.processInfo.systemUptime - started) * 1000))) }
    init(_ hand: TypingHand) { trace = ChoiceTrace(hand: hand) }
}

final class ChoiceFeedback {
    let rule: AppRule
    let id: UUID
    let store: ChoiceStore
    var draft: ChoiceAttempt?
    init?(editor: String?, settings: inout Settings, store: ChoiceStore = .shared) {
        guard let editor, let rule = settings.rules.first(where: { $0.id == editor }),
            rule.allowsFeedback, settings.correction != .disabled, let id = rule.feedbackID
        else { return nil }
        self.rule = rule
        self.id = id
        self.store = store
        if settings.useLearnedCorrections { try? store.read(id).apply(to: &settings) }
    }

    func begin(_ c: Composer) {
        guard draft == nil, !c.normal, !c.literal, rule.isLearning else {
            return
        }
        draft = ChoiceAttempt(c.settings.typingHand)
    }

    // Close an existing interaction even if editing left the decoder.
    // No new text, keys or votes are recorded on these paths.
    func close(_ result: ChoiceTrace.Resolution) {
        defer { draft = nil }
        guard rule.isLearning, !IsSecureEventInputEnabled(), let item = draft,
            let previous = item.recorded, !previous.finished, previous.resolution == nil
        else { return }
        var trace = previous
        trace.resolution = result
        trace.elapsedMS = item.elapsed
        persist(
            trace, previous: previous, newVote: nil, oldVote: item.vote, weighted: false,
            wasWeighted: item.weighted)
    }
    func track(_ action: ChoiceTrace.Action, input: Composer, done: Bool = false) {
        guard rule.isLearning, var item = draft else { return }
        guard !IsSecureEventInputEnabled(), !input.normal, !input.literal, !input.raw.isEmpty,
            !input.choosingCapital, !input.spellingLetters, input.endingStem == nil
        else { close(.ended); return }
        let lower = input.raw.lowercased()
        let hand = input.settings.typingHand
        guard lower.allSatisfy(hand.handles) else { close(.ended); return }
        let picked = action == .cycle || action == .click
        if picked { item.selected = true }
        if action == .revise || action == .reopen || action == .undo { item.selected = false }
        let ms = item.elapsed
        if action == .reopen {
            item.reopenedWord = input.final
            item.quickRetry = item.trace.finished && (0...1500).contains(ms - item.trace.elapsedMS)
        }
        let index = max(1, (input.choice ?? 2) - 1)
        var trace = item.trace
        if action == .reopen || action == .undo { trace.wasReopened = true }
        trace.resolution = nil
        trace.hour = ChoiceData.hour
        trace.elapsedMS = ms
        trace.options = max(0, input.readings.count - 2)
        trace.finished = done && action != .original && action != .undo
        trace.changed = trace.finished && index != 1
        if action == .cycle { trace.cycles += 1 }
        trace.steps.append(.init(action: action, ms: ms, rank: index))
        if trace.steps.count > 32 { trace.steps.removeFirst() }
        if picked {
            trace.group =
                input.engine.decoder?.invokeMethod("commonAlternatives", withArguments: [lower])?.toArray()
                as? [String] ?? []
        }
        var nextVote: String?
        if trace.finished, item.selected, input.choice != nil,
            let pair = input.engine.decoder?.invokeMethod(
                "voteID",
                withArguments: [
                    input.prefix, lower, input.final.lowercased(),
                ])?.toString(), !pair.isEmpty
        {
            nextVote = hand.rawValue + "." + pair
        }
        if trace.finished, let prior = item.reopenedWord {
            trace.resolution = prior == input.final ? .kept : .replaced
        }
        let oldVote = item.vote, previous = item.recorded
        let wasWeighted = item.weighted
        item.weighted =
            nextVote != nil && item.quickRetry && trace.resolution == .replaced
            && item.reopenedWord?.lowercased() != input.final.lowercased()
        item.vote = nextVote
        item.trace = trace
        item.recorded = trace
        draft = item
        persist(
            trace, previous: previous, newVote: nextVote, oldVote: oldVote, weighted: item.weighted,
            wasWeighted: wasWeighted)
    }
    private func persist(
        _ trace: ChoiceTrace, previous: ChoiceTrace?, newVote nextVote: String?, oldVote: String?,
        weighted: Bool, wasWeighted: Bool
    ) {
        ChoiceStore.work.async { [id, store, rule] in
            do {
                try store.change(id) { data, current in
                    guard let current, current.id == rule.id, current.learningSession == rule.learningSession
                    else { return }
                    data.update(current) { session in
                        session.record(trace, replacing: previous)
                        if oldVote != nextVote || weighted != wasWeighted {
                            session.vote(
                                nextVote, replacing: oldVote, correction: weighted,
                                replacingCorrection: wasWeighted)
                        }
                    }
                }
            } catch { NSLog("Zerkalo could not save local choice data.") }
        }
    }
}

extension InputSession {
    func watchChoices(in editor: String?, store: ChoiceStore = .shared) {
        feedback = ChoiceFeedback(editor: editor, settings: &state.settings, store: store)
    }
    func cycleChoice() {
        state.cycle()
        if state.choice != nil { feedback?.track(.cycle, input: state) }
    }
    func finishChoice(_ action: ChoiceTrace.Action) -> ChoiceAttempt? {
        defer { feedback?.draft = nil }
        feedback?.track(action, input: state, done: true)
        return feedback?.draft
    }
}
