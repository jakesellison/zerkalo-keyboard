import Cocoa
import Carbon
import InputMethodKit
import FoundationModels

extension InputSession {
    // Read the actual visible target on both press and release. Predictions
    // in flight and secondary Next rows must never insert an unseen word.
    var displayedNext: String? {
        guard !reviewChoices, let head = forecast.heads.first else { return nil }
        if nextPreview.visible { return nextPreview.text == head ? head : nil }
        return reviewing && bar.nextOnlyWord == head ? head : nil
    }

    func beginNext(_ client: IMKTextInput) {
        nextExpiry?.cancel()
        nextExpiry = nil
        nextPreview.hide()
        guard state.settings.prediction != .off, !state.normal, state.oneHand, !state.prefix.isEmpty,
            let last = recent.last
        else { forecast.clear(); return }
        let prefix = state.prefix
        // Keep the gray word available after the correction bar times out.
        let expire = DispatchWorkItem { [weak self] in
            self?.nextPreview.hide()
            self?.nextExpiry = nil
        }
        nextExpiry = expire
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: expire)
        forecast.hand = state.settings.typingHand
        forecast.begin(prefix, mode: state.settings.prediction) { [weak self] in
            guard let self, self.state.prefix == prefix, !self.state.normal, !self.state.literal,
                self.recent.last?.start == last.start
            else { return }
            if self.state.raw.isEmpty {
                self.showNext(client)
                if self.reviewing { self.renderReview(client, immediate: true) }
            } else if self.state.choice == nil && !self.state.editingInitial {
                self.state.consider(self.forecast.heads, late: true)
                self.showChoices(client, immediate: false)
            }
        }
        showNext(client)
    }

    private func showNext(_ client: IMKTextInput) {
        guard nextExpiry != nil, let first = forecast.heads.first, let last = recent.last else { return }
        nextPreview.nextWord(first, after: last, client: client) { [weak self] in
            guard let self, self.reviewing else { return }
            self.renderReview(client, immediate: true)
        }
    }

    func acceptNext(_ word: String, client: IMKTextInput) {
        let inline = nextPreview.visible && nextPreview.text == word
        guard reviewing || inline, !state.normal, state.oneHand, state.raw.isEmpty,
            state.prefix == forecast.context, forecast.heads.contains(word),
            !IsSecureEventInputEnabled(), let previous = recent.last, previous.matches(client),
            !inline || InlineEnding.atEnd(NSMaxRange(previous.range), client: client)
        else {
            stopReview()
            forecast.clear()
            return
        }
        stopReview()
        state.append(state.physicalKeys(word))
        if !state.readings.dropFirst(2).contains(word) { state.readings.append(word) }
        state.choice = state.readings[2...].firstIndex(of: word)
        remember(state, at: NSMaxRange(previous.range), predicted: true)
        let text = state.finish(space: true)
        client.insertText(text + " ", replacementRange: noRange)
        offerReview(client, at: ProcessInfo.processInfo.systemUptime, immediate: true)
    }
}
