import Cocoa
import InputMethodKit

// Only revisit our own adjacent commits in this editor. Never infer a range
// from the cursor alone, e.g. after a replacement made by the host app.
struct RecentWord {
    var input: Composer
    var start: Int
    let predicted: Bool
    var priorChoice: Int?
    var attempt: ChoiceAttempt?
    var text: String { input.final + " " }
    var range: NSRange { NSRange(location: start, length: text.utf16.count) }

    func matches(_ client: IMKTextInput, includingSpace: Bool = true) -> Bool {
        let text = includingSpace ? self.text : input.final
        let range = NSRange(location: start, length: text.utf16.count)
        let caret = client.selectedRange()
        guard caret.length == 0, caret.location == NSMaxRange(range) else { return false }
        let marked = client.markedRange()
        guard marked.location == NSNotFound || marked.length == 0 else { return false }
        var actual = NSRange(location: NSNotFound, length: 0)
        guard let current = client.string(from: range, actualRange: &actual),
            actual == range, current == text
        else { return false }
        return true
    }
}

extension InputSession {
    // Remember the boundary before marking the first key, even if the hand
    // isn't known yet. Composer.formatted keeps two-handed input literal.
    func prepareSentence(_ client: IMKTextInput, replacingLetter: Bool, continuingWord: Bool = false) {
        state.sentenceInitial = false
        // A verified boundary also lets short words resume one-handed typing.
        guard state.normal || state.settings.caps != .off
            || (continuingWord && (state.prefix.isEmpty || !recent.isEmpty))
        else { return }
        let caret = client.selectedRange()
        guard caret.location != NSNotFound, caret.location >= 0 else { return }
        // Typing over a selection starts at its leading edge.
        prepareBoundary(client, at: caret.location, replacingLetter: replacingLetter,
            continuingWord: continuingWord && caret.length == 0)
    }

    func prepareBoundary(_ client: IMKTextInput, at offset: Int, replacingLetter: Bool, continuingWord: Bool = false) {
        if offset == 0 {
            // A chat editor can clear its contents without changing focus.
            if !state.prefix.isEmpty || !recent.isEmpty {
                state.prefix = ""
                recent.removeAll()
                forecast.clear()
            }
            state.sentenceInitial = true
            return
        }
        guard !state.afterApostrophe, !replacingLetter || continuingWord else { return }
        // A host can replace a draft with a new line or an empty chat
        // paragraph without deactivating this input source.
        if !state.prefix.isEmpty, let last = recent.last, NSMaxRange(last.range) == offset { return }
        let count = min(24, offset)
        let span = NSRange(location: offset - count, length: count)
        var actual = NSRange(location: NSNotFound, length: 0)
        guard let text = client.string(from: span, actualRange: &actual),
            actual == span, text.utf16.count == count
        else { return }
        if continuingWord {
            state.continueWord(before: text, complete: span.location == 0)
            if state.endingStem != nil {
                state.prefix = ""
                recent.removeAll()
                forecast.clear()
                return
            }
        }
        guard !replacingLetter, state.normal || state.settings.caps != .off else { return }
        state.sentenceInitial = Composer.sentenceStart(before: text, complete: span.location == 0)
        if state.sentenceInitial && !state.prefix.isEmpty {
            state.prefix = ""
            recent.removeAll()
            forecast.clear()
        }
    }
    static func followsLetter(_ client: IMKTextInput) -> Bool {
        let caret = client.selectedRange()
        guard caret.length == 0, caret.location != NSNotFound, caret.location > 0 else { return false }
        let range = NSRange(location: caret.location - 1, length: 1)
        var actual = NSRange(location: NSNotFound, length: 0)
        guard let text = client.string(from: range, actualRange: &actual), actual == range else { return false }
        return text.last?.isLetter == true
    }

    func remember(
        _ input: Composer, at start: Int, predicted: Bool = false, attempt: ChoiceAttempt? = nil
    ) {
        guard start >= 0, start != NSNotFound, start < Int.max - 1024 else {
            recent.removeAll()
            return
        }
        if let prior = recent.last, NSMaxRange(prior.range) != start { recent.removeAll() }
        recent.append(
            RecentWord(input: input, start: start, predicted: predicted, attempt: attempt))
        if recent.count > 24 { recent.removeFirst() }
    }

    func undoLast(_ client: IMKTextInput) {
        guard reviewing, state.raw.isEmpty, var last = recent.last, last.matches(client) else { return }
        stopReview()
        forecast.clear()
        let old = last.range
        recent.removeLast()
        state = last.input
        feedback?.draft = last.attempt
        last.attempt = finishChoice(.undo)
        if let previous = last.priorChoice {
            last.input.choice = previous
            last.priorChoice = nil
            recent.append(last)
            state = last.input
            _ = state.finish(space: true)
            client.insertText(last.text, replacementRange: old)
        } else if last.predicted {
            let prefix = state.prefix
            state = Composer(settings: state.settings, prefix: prefix, oneHand: true)
            client.insertText("", replacementRange: old)
        } else {
            let raw = state.originalKeys
            _ = state.finish(space: true, exact: true)
            if raw != last.input.final { client.insertText(raw + " ", replacementRange: old) }
        }
    }

    func reopen(_ client: IMKTextInput, clickedWord: Bool = false, repeating: Bool = false) -> Bool {
        guard let last = recent.last, last.matches(client, includingSpace: !clickedWord) else {
            recent.removeAll()
            return false
        }
        recent.removeLast()
        state = last.input
        feedback?.draft = last.attempt
        feedback?.track(.reopen, input: state)
        state.reopenChoices()
        var range = last.range
        if clickedWord {
            // A click committed just the word, so delete its last letter.
            range.length -= 1
            state.back()
        }
        display(client, replacing: range, repeatingDelete: repeating)
        return true
    }

    private static let reviewDuration: TimeInterval = 2
    func advancePrevious(_ client: IMKTextInput, at time: TimeInterval) -> Bool {
        guard reviewing, let then = lastSpace, time >= then, time - then < Self.reviewDuration,
            let last = recent.last, let options = last.input.suggestions,
            last.matches(client)
        else { return false }
        let index = (options.selected + 1) % options.words.count
        replacePrevious(client, index: index, at: time)
        return true
    }

    private func replacePrevious(_ client: IMKTextInput, index: Int, at time: TimeInterval?) {
        guard var last = recent.popLast() else { return }
        let old = last.range
        last.priorChoice = last.input.choice ?? 2
        last.input.choice = index + 2
        state = last.input
        feedback?.draft = last.attempt
        last.attempt = finishChoice(time == nil ? .click : .cycle)
        _ = state.finish(space: true)
        recent.append(last)
        client.insertText(last.text, replacementRange: old)
        stopReview()
        if let time {
            offerReview(client, at: time, immediate: true, showPrevious: true)
        } else {
            offerReview(client, at: ProcessInfo.processInfo.systemUptime, immediate: true)
        }
    }

    // The first Space commits immediately. A second tap has a two-second
    // correction window, independent of the prediction disclosure.
    func offerReview(
        _ client: IMKTextInput, at time: TimeInterval, immediate: Bool = false, showPrevious: Bool = false
    ) {
        guard !state.normal, recent.last != nil else { forecast.clear(); return }
        beginNext(client)
        guard recent.last?.input.suggestions != nil || state.oneHand else { return }
        lastSpace = time
        reviewing = true
        reviewChoices = showPrevious
        renderReview(client, immediate: immediate)
        scheduleClose(after: Self.reviewDuration)
    }

    private func scheduleClose(after delay: TimeInterval) {
        reviewTimer?.cancel()
        let close = DispatchWorkItem { [weak self] in self?.stopReview(keepNext: true) }
        reviewTimer = close
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: close)
    }

    func renderReview(_ client: IMKTextInput, immediate: Bool) {
        guard reviewing, let last = recent.last else { return }
        let predictions = Array(forecast.heads.prefix(3))
        var model = last.input.suggestions ?? Suggestions(words: [], selected: 0)
        guard !model.words.isEmpty || !predictions.isEmpty else { return }
        // Space ends the word. Its alternatives only return when the user
        // explicitly revisits it, and only while replacement is still safe.
        let style: Composer.Presentation = reviewChoices ? .full : .hidden
        if style == .hidden {
            if predictions.isEmpty || nextPreview.visible || nextPreview.isPending { bar.hide(); return }
            // Preserve access to next words when the host has no usable caret.
            model = Suggestions(words: [], selected: 0)
        }
        guard last.matches(client) else { stopReview(); return }
        model.next = predictions
        model.allowsDisclosure =
            !model.words.isEmpty && !predictions.isEmpty && (nextPreview.visible || nextPreview.isPending)
        model.expanded = expandedNext
        bar.show(
            model, anchor: SuggestionBar.anchor(for: client), immediate: immediate, reviewing: true,
            toggle: { [weak self] in
                guard let self, self.reviewing, last.matches(client) else { return }
                self.expandedNext.toggle()
                self.renderReview(client, immediate: true)
                // Give the pointer time to reach the exposed words, without
                // extending the two-second Space correction shortcut.
                self.scheduleClose(after: self.expandedNext ? 4 : Self.reviewDuration)
            }
        ) { [weak self] index in
            guard let self, self.reviewing, !IsSecureEventInputEnabled() else { return }
            if index < 0 {
                guard predictions.indices.contains(-index - 1) else { return }
                self.acceptNext(predictions[-index - 1], client: client)
            } else if last.matches(client) {
                self.replacePrevious(client, index: index, at: nil)
            }
        }
    }

    func stopReview(keepNext: Bool = false) {
        if !keepNext {
            nextExpiry?.cancel()
            nextExpiry = nil
            nextPreview.hide()
        }
        reviewTimer?.cancel()
        reviewTimer = nil
        if reviewing { bar.hide() }
        expandedNext = false
        reviewing = false
        reviewChoices = false
        lastSpace = nil
    }
}
