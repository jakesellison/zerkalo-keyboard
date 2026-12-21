import Cocoa
import InputMethodKit
import JavaScriptCore
import Carbon

@objc(ZerkaloController)
final class ZerkaloController: IMKInputController {
    private let connection = EditorConnection()
    private var engine: Engine { connection.current?.state.engine ?? Engine.shared }
    override func menu() -> NSMenu! {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Zerkalo", action: #selector(openLab(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Edit Personal Words…", action: #selector(editWords(_:)), keyEquivalent: "")
        return menu
    }
    @objc func openLab(_ sender: Any?) {
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: "studio.redducks.ZerkaloLab"),
            workspace.open(url)
        else { NSSound.beep(); return }
    }
    @objc func editWords(_ sender: Any?) {
        let file = engine.vocabulary
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: file.path) {
                try Data().write(to: file, options: .withoutOverwriting)
            }
            engine.lastRead = .distantPast
            if !NSWorkspace.shared.open(file) { NSSound.beep() }
        } catch { NSSound.beep() }
    }
    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        let editor = (sender as? IMKTextInput)?.bundleIdentifier() ?? client()?.bundleIdentifier()
        connection.invalidate()
        if !IsSecureEventInputEnabled() { _ = connection.session(for: editor) }
    }
    override func deactivateServer(_ sender: Any!) {
        commitComposition(sender)
        connection.invalidate()
        super.deactivateServer(sender)
    }
    override func commitComposition(_ sender: Any!) {
        guard !IsSecureEventInputEnabled(), let editor = (sender as? IMKTextInput)?.bundleIdentifier(),
            editor == connection.editor
        else { connection.invalidate(); return }
        connection.current?.commitComposition(sender)
    }
    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(
            NSEvent.EventTypeMask.keyDown.union(.flagsChanged).union(.leftMouseDown).union(.rightMouseDown)
                .rawValue)
    }
    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        connection.handle(event, client: sender)
    }
}

// IMK can deliver an event on a newly registered input source before the
// usual activation callback. Resolve the actual client before processing it.
// Never carry a draft or a learning permission across an app boundary.
final class EditorConnection {
    private let store: ChoiceStore
    private(set) var current: InputSession?
    private(set) var editor: String?
    init(store: ChoiceStore = .shared) { self.store = store }

    func invalidate() {
        current?.forecast.clear()
        current?.cancelDeleteTask()
        current?.stopReview()
        current?.bar.hide()
        current = nil
        editor = nil
    }

    func session(for id: String?) -> InputSession? {
        guard let id, !id.isEmpty else { invalidate(); return nil }
        if let current, editor == id { return current }
        invalidate()
        let session = InputSession()
        session.state.settings = Settings.keyboard(for: id, from: store.settingsURL)
        if id == "studio.redducks.ZerkaloLab" || id == "studio.redducks.ZerkaloLab.Private" {
            session.state.settings.correction = .disabled
        }
        (session.state.settings.appearance ?? .system).apply()
        session.watchChoices(in: id, store: store)
        session.state.engine.reload(force: true)
        editor = id
        current = session
        return session
    }

    func handle(_ event: NSEvent?, client sender: Any?) -> Bool {
        guard let event, let client = sender as? IMKTextInput, !IsSecureEventInputEnabled()
        else { invalidate(); return false }
        guard let active = session(for: client.bundleIdentifier()) else { return false }
        return active.handle(event, client: client)
    }
}

final class InputSession {
    private var padShortcut = PadShortcut()
    private var afterWordMark = false
    private var afterDeletion = false
    private(set) var pad: SymbolPad?

    private func showPad(_ c: IMKTextInput) {
        guard let pad else { return }
        bar.showPad(pad, anchor: SuggestionBar.anchor(for: c)) { [weak self] i in
            guard let self, self.pad != nil, !IsSecureEventInputEnabled() else { return }
            if i == -2 {
                self.closePad(c)
            } else if i == -1 {
                self.pad?.advance(); self.showPad(c)
            } else if pad.symbols.indices.contains(i) {
                self.insertSymbol(String(pad.symbols[i]), in: c)
            }
        }
        // An invisible layer must never remap the user's next letter.
        if !bar.visible { self.pad = nil }
    }
    private func closePad(_ c: IMKTextInput) {
        pad = nil
        bar.hide()
        if !state.raw.isEmpty { showChoices(c, immediate: true) }
    }
    private func insertSymbol(_ value: String, in c: IMKTextInput) {
        guard var current = pad else { return }
        // Commit the displayed choice and mark in a single replacement.
        // A literal number never enters the spelling or prediction engine.
        if !state.raw.isEmpty { state.prepareWordCommit() }
        let text = state.raw.isEmpty ? "" : state.final
        let next = state.afterMark(value)
        if !text.isEmpty && c.bundleIdentifier() == feedback?.rule.id { _ = finishChoice(.punctuation) }
        recent.removeAll()
        afterWordMark = (!text.isEmpty || clicked) && !state.normal && value.first?.isPunctuation == true
        state = next
        clicked = false
        let wasSymbols = current.page != 0
        let more = current.keepOpen(after: value)
        pad = more ? current : nil
        if !more { bar.hide() }
        c.insertText(text + value, replacementRange: noRange)
        if more && wasSymbols { showPad(c) }
    }
    private func handlePad(_ e: NSEvent, _ c: IMKTextInput) -> Bool? {
        let hand = state.settings.typingHand
        let action = padShortcut.action(e, hand: hand, open: pad != nil)
        if e.type == .flagsChanged && (e.keyCode == hand.option || (pad != nil && e.keyCode == hand.shift)) {
            shiftTap = nil; thumb = nil
            guard let action else { return false }
            cancelDeleteTask()
            if action == "⇧" {
                pad?.advance(); showPad(c)
            } else if pad != nil {
                closePad(c)
            } else {
                forecast.clear(); stopReview()
                pad = SymbolPad(hand: hand)
                showPad(c)
            }
            return false
        }
        guard let current = pad else { return nil }
        thumb = nil; shiftTap = nil
        if e.type == .flagsChanged { return false }
        if e.type == .keyDown
            && e.modifierFlags.intersection([.command, .control, .shift, .option, .function]).isEmpty
        {
            if e.keyCode == 53 { closePad(c); return true }
            if e.keyCode == 51 && state.raw.isEmpty { return false }
            if let key = e.characters, let value = current.output(key) {
                insertSymbol(value, in: c)
                return true
            }
        }
        pad = nil
        bar.hide()
        return nil
    }
    var feedback: ChoiceFeedback?
    var state = Composer()
    private(set) var entry = WordEntry()
    #if CONTROLLER_TEST
        var dictionaryURL = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    #else
        private var dictionaryURL: URL { state.engine.vocabulary }
    #endif

    private func performEntry(_ action: WordEntry.Action, _ c: IMKTextInput) {
        thumb = nil; shiftTap = nil; padShortcut = PadShortcut()
        cancelDeleteTask()
        stopReview(); forecast.clear(); bar.inline.hide()
        switch action {
        case .pass:
            entry = WordEntry()
            bar.hide()
            return
        case .cancel:
            entry = WordEntry()
        case .redraw:
            entry.fixedPrefix = state.endingStem ?? ""
            entry.offerContext(state.prefix)
        case .save:
            do {
                let text = try PersonalWords.add(entry.spelling, context: entry.savedContext, to: dictionaryURL)
                state.engine.applyVocabulary(text)
                feedback?.close(.dictionary)
                state.choosePersonalWord(entry.word)
                entry = WordEntry()
                bar.hide()
                remember(state, at: c.markedRange().location)
                let word = state.finish(space: true)
                c.insertText(word, replacementRange: noRange)
                clicked = true; state.literal = true
                return
            } catch {
                entry.error =
                    (error as? PersonalWords.Failure)?.errorDescription ?? "Couldn’t save. Check Dictionary."
            }
        }
        showChoices(c, immediate: true)
        if !bar.visible { entry = WordEntry() }
    }
    let bar = SuggestionBar()
    let forecast = Forecast()
    let noRange = NSRange(location: NSNotFound, length: 0)
    let nextPreview = InlineEnding()
    var nextExpiry: DispatchWorkItem?
    var thumbWord: String?
    var thumb: TimeInterval?
    private var lastThumbRelease: TimeInterval?
    var shiftTap: TimeInterval?
    private var lastShiftRelease: TimeInterval?
    var recent = [RecentWord]()
    var lastSpace: TimeInterval?
    var clicked = false
    var reviewing = false
    var reviewChoices = false
    var expandedNext = false
    var reviewTimer: DispatchWorkItem?
    private var deleteTask: DispatchWorkItem?
    func cancelDeleteTask() {
        deleteTask?.cancel()
        deleteTask = nil
    }
    func display(_ c: IMKTextInput, replacing range: NSRange? = nil, repeatingDelete: Bool = false) {
        let s = state.shown
        c.setMarkedText(
            s, selectionRange: NSRange(location: s.utf16.count, length: 0), replacementRange: range ?? noRange)
        // Only coalesce hardware repeats. A tap should update the open
        // panel in place, even when the user types again immediately.
        if repeatingDelete {
            bar.hide()
            let task = DispatchWorkItem { [weak self] in
                guard let self, !IsSecureEventInputEnabled() else { return }
                self.deleteTask = nil
                self.state.restoreChoices()
                self.showChoices(c, immediate: true)
            }
            deleteTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: task)
        } else {
            state.restoreChoices()
            showChoices(
                c,
                immediate: state.revealed || state.editBase != nil || state.choice != nil
                    || state.choosingCapital
                    || state.endingStem != nil)
        }
    }
    func showChoices(_ c: IMKTextInput, immediate: Bool) {
        guard !state.normal, var model = state.liveChoices else { bar.hide(); return }
        if state.canAddWord { model.entry = entry }
        let style = entry.active ? Composer.Presentation.full : state.presentation
        if style == .hidden && state.inlineEnding == nil { bar.hide(); return }
        let anchor = SuggestionBar.anchor(for: c)
        model.limited = style != .full
        bar.inline.preview(
            entry.active ? nil : state.inlineEnding, stem: state.shown, anchor: anchor, client: c
        ) { [weak self] in
            guard let self, style == .hidden, self.state.liveChoices?.words == model.words else { return }
            self.presentChoices(c, model: model, anchor: anchor, immediate: true)
        }
        if style == .hidden { bar.hide(keepingInline: true); return }
        presentChoices(c, model: model, anchor: anchor, immediate: immediate)
    }
    private func presentChoices(_ c: IMKTextInput, model: Suggestions, anchor: NSRect, immediate: Bool) {
        bar.show(model, anchor: anchor, immediate: immediate) { [weak self] index in
            guard let self, !IsSecureEventInputEnabled(),
                self.state.liveChoices?.words == model.words
            else { return }
            if model.entry != nil && index == WordEntry.add {
                let action = self.entry.activate()
                self.performEntry(action, c)
                return
            }
            if index == WordEntry.context {
                self.entry.includeExample.toggle()
                self.performEntry(.redraw, c)
                return
            }
            if index == WordEntry.cancel { self.performEntry(.cancel, c); return }
            guard model.words.indices.contains(index) else { return }
            if self.state.suggestions == nil && index == 0 {
                self.entry = WordEntry()
                self.flush(c, exact: self.state.final == self.state.originalKeys, acceptCompletion: true)
                self.state.literal = true
                return
            }
            self.entry = WordEntry()
            self.state.choice = index + 2
            if self.state.choosingCapital || self.state.spellingLetters {
                self.display(c)
                return
            }
            self.bar.hide()
            let attempt = self.finishChoice(.click)
            self.remember(self.state, at: c.markedRange().location, attempt: attempt)
            let word = self.state.finish(space: true)
            c.insertText(word, replacementRange: self.noRange)
            self.clicked = true
            self.state.literal = true
        }
    }
    func flush(_ c: IMKTextInput, space: Bool = false, exact: Bool = false, acceptCompletion: Bool = false) {
        bar.hide()
        let active = !state.raw.isEmpty
        if active && space {
            state.prepareWordCommit()
            let attempt = finishChoice(.space)
            remember(state, at: c.markedRange().location, attempt: attempt)
        } else if !space {
            if active && acceptCompletion && !exact { state.prepareWordCommit() }
            if active && !exact && c.bundleIdentifier() == feedback?.rule.id {
                _ = finishChoice(acceptCompletion ? .punctuation : .commit)
            }
            feedback?.close(.ended)
            recent.removeAll()
        }
        let text = state.finish(space: space, exact: exact, acceptCompletion: acceptCompletion)
        if active { c.insertText(text + (space ? " " : ""), replacementRange: noRange) }
    }
    func commitComposition(_ sender: Any!) {
        endComposition(committingTo: sender as? IMKTextInput)
    }

    private func endComposition(committingTo client: IMKTextInput?) {
        entry = WordEntry()
        afterDeletion = false
        afterWordMark = false
        pad = nil; padShortcut = PadShortcut()
        forecast.clear()
        cancelDeleteTask()
        clicked = false; stopReview(); recent.removeAll()
        if let client {
            flush(client)
        } else {
            feedback?.close(.ended)
            bar.hide()
        }
        state = Composer(settings: state.settings); thumb = nil; shiftTap = nil; thumbWord = nil
    }

    // A chat editor can clear a field without a key event or IMK callback.
    // Check before literal pass-through, Space or Backspace. Chromium can
    // report length zero throughout a live edit, so never use length alone.
    private func discardDetachedDraft(_ client: IMKTextInput) {
        guard state.literal || !state.raw.isEmpty || !recent.isEmpty || !state.prefix.isEmpty,
            client.selectedRange().location == 0
        else { return }
        let marked = client.markedRange()
        guard marked.location == NSNotFound || marked.length == 0 else { return }
        endComposition(committingTo: nil)
    }

    func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let e = event, let c = sender as? IMKTextInput else { return false }
        if state.settings.correction == .disabled { feedback = nil; return false }
        if let feedback, c.bundleIdentifier() != feedback.rule.id { self.feedback = nil }
        if IsSecureEventInputEnabled() {
            feedback = nil
            endComposition(committingTo: nil)
            return false
        }
        if e.type == .keyDown { discardDetachedDraft(c) }
        let followsWord = afterWordMark || clicked
        let replacingLetter = afterDeletion
        if e.type == .keyDown { afterWordMark = false; afterDeletion = false }
        if entry.active && !bar.visible { entry = WordEntry() }
        if let action = entry.handle(
            e, hand: state.settings.typingHand,
            canFocus: bar.visible && bar.addButton != nil && pad == nil && !reviewing && state.canAddWord)
        {
            performEntry(action, c)
            if action != .pass { return e.type == .keyDown }
        }
        if state.settings.symbolShortcut != false, let handled = handlePad(e, c) { return handled }
        if state.settings.undoShift && e.type == .flagsChanged && e.keyCode == state.settings.typingHand.shift {
            thumb = nil
            let flags = e.modifierFlags.intersection([.shift, .command, .option, .control, .function])
            if flags == [.shift],
                reviewing || (!state.raw.isEmpty && !state.normal && !state.literal)
            {
                shiftTap = e.timestamp
            } else {
                if flags.isEmpty, let start = shiftTap, (0..<0.6).contains(e.timestamp - start),
                    lastShiftRelease != e.timestamp
                {
                    lastShiftRelease = e.timestamp
                    if state.raw.isEmpty {
                        undoLast(c)
                    } else {
                        cancelDeleteTask()
                        state.restoreChoices()
                        state.toggleInitial()
                        display(c)
                    }
                }
                shiftTap = nil
            }
            return false
        }
        shiftTap = nil
        if e.type == .flagsChanged {
            // A second tap at the end of a prediction chain must never rewrite
            // the last word. Preserve correction cycling on manually typed words.
            let retry = reviewing && forecast.heads.isEmpty && recent.last?.predicted == false
            if state.settings.useThumb && e.keyCode == state.settings.typingHand.command
                && (!state.normal || (!state.literal && state.raw.count >= 2))
                && (!state.raw.isEmpty || displayedNext != nil || retry)
            {
                let flags = e.modifierFlags.intersection([.command, .option, .control, .shift, .function])
                if flags == [.command] {
                    thumb = e.timestamp
                    thumbWord = displayedNext
                } else {
                    if flags.isEmpty, let t = thumb, e.timestamp >= t, e.timestamp - t < 0.8 {
                        // Some Chromium hosts forward the same press/release
                        // pair twice. Act immediately, ignoring its duplicate.
                        let now = ProcessInfo.processInfo.systemUptime
                        thumb = nil
                        if let lastThumbRelease, now - lastThumbRelease < 0.045 { return false }
                        lastThumbRelease = now
                        cancelDeleteTask()
                        if let word = thumbWord {
                            if displayedNext == word { acceptNext(word, client: c) }
                        } else if retry {
                            if let last = recent.last, last.input.suggestions != nil,
                                last.input.presentation == .hidden, !bar.visible, last.matches(c)
                            {
                                recent[recent.count - 1].input.revealed = true
                                reviewChoices = true
                                renderReview(c, immediate: true)
                            } else if !advancePrevious(c, at: e.timestamp) {
                                stopReview()
                            }
                        } else if state.normal {
                            // Only a bare tap requests decoding. Command shortcuts
                            // cancel the pending tap on keyDown as usual.
                            state.reconsiderHand(requested: true)
                            if !state.normal { display(c) }
                        } else if !state.raw.isEmpty {
                            if !bar.visible
                                && ((state.suggestions != nil && state.presentation == .hidden)
                                    || (state.suggestions == nil && state.canAddWord))
                            {
                                feedback?.track(.reveal, input: state)
                                state.revealed = true
                                showChoices(c, immediate: true)
                            } else if state.canAddWord && entry.focusAfterLast(state.liveChoices) {
                                performEntry(.redraw, c)
                            } else {
                                cycleChoice()
                                display(c)
                            }
                        }
                    }
                    thumb = nil
                }
            } else {
                thumb = nil
            }
            return false
        }
        thumb = nil
        lastThumbRelease = nil
        cancelDeleteTask()
        guard e.type == .keyDown else { commitComposition(sender); return false }
        let flags = e.modifierFlags
        if clicked {
            clicked = false
            if e.keyCode == 51 && flags.intersection([.shift, .control, .option, .command]).isEmpty {
                state.literal = false
                forecast.clear()
                if reopen(c, clickedWord: true, repeating: e.isARepeat) { return true }
            }
            if e.keyCode == 49 && flags.intersection([.shift, .control, .option, .command]).isEmpty {
                state.literal = false
                // The host inserts this space. Check it before offering a continuation.
                let prefix = state.prefix
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.state.prefix == prefix, self.state.raw.isEmpty,
                        !IsSecureEventInputEnabled(), self.recent.last?.matches(c) == true
                    else { return }
                    self.offerReview(c, at: e.timestamp)
                }
                return false
            }
            recent.removeAll()
        }
        if state.settings.cycleSpace && e.keyCode == 49 && state.raw.isEmpty && !state.literal && !e.isARepeat
            && flags.intersection([.shift, .control, .option, .command]).isEmpty
            && advancePrevious(c, at: e.timestamp)
        {
            return true
        }
        if e.keyCode == 53 && (reviewing || nextExpiry != nil) { stopReview(); forecast.clear(); return true }
        if reviewing && e.keyCode == 125
            && flags.intersection([.command, .control, .option, .shift]) == .option,
            let last = recent.last, last.input.suggestions != nil, last.matches(c)
        {
            if reviewChoices { return advancePrevious(c, at: e.timestamp) }
            reviewChoices = true
            renderReview(c, immediate: true)
            return true
        }
        stopReview()
        if !flags.intersection([.command, .control]).isEmpty {
            let normal = state.normal
            commitComposition(sender)
            state.normal = normal
            return false
        }
        if flags.contains(.option) && !e.insertsTypographicMark {
            if e.keyCode == 125 && !state.normal && !state.raw.isEmpty {
                cycleChoice(); display(c); return true
            }
            commitComposition(sender); return false
        }
        if e.keyCode == 125 && bar.visible && !flags.contains(.shift) {
            cycleChoice(); display(c); return true
        }
        switch e.keyCode {
        case 49:
            let active = !state.raw.isEmpty
            if active {
                flush(c, space: true)
                if !e.isARepeat && !flags.contains(.shift) {
                    offerReview(c, at: e.timestamp)
                }
            } else {
                forecast.clear(); recent.removeAll();
                state = Composer(settings: state.settings, normal: state.normal)
            }
            state.literal = false
            return active
        case 51:
            if state.raw.isEmpty {
                forecast.clear()
                if !state.literal && !flags.contains(.shift) && reopen(c, repeating: e.isARepeat) {
                    return true
                }
                afterDeletion = !state.literal && !state.normal && !flags.contains(.shift)
                recent.removeAll();
                state = Composer(settings: state.settings, literal: state.literal, normal: state.normal);
                return false
            }
            if feedback?.draft?.selected == true { feedback?.track(.revise, input: state) }
            feedback?.draft?.quickRetry = false
            let editingSuffix = state.endingStem != nil
            state.back()
            if state.raw.isEmpty {
                feedback?.close(.deleted)
                afterDeletion = editingSuffix && !flags.contains(.shift)
                bar.hide()
                c.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: noRange)
            } else {
                display(c, repeatingDelete: e.isARepeat)
            }
            return true
        case 53:
            guard !state.raw.isEmpty else { return false }
            forecast.clear()
            _ = finishChoice(.original)
            flush(c, exact: true); state.literal = true; return true
        default: break
        }
        guard let str = e.characters, str.count == 1, let ch = str.lowercased().first else {
            commitComposition(sender); return false
        }
        if let key = state.capitalKey(e) {
            let adjacent =
                key == "/" && state.settings.caps != .off && state.raw.isEmpty
                && (followsWord || (state.prefix.isEmpty && Self.followsLetter(c)))
            if state.raw.isEmpty {
                prepareSentence(c, replacingLetter: replacingLetter)
                feedback?.begin(state)
            }
            state.appendCapital(key, followsWord: adjacent)
            display(c)
            return true
        }
        if state.startsAnotherWord(str) {
            forecast.clear()
            flush(c, acceptCompletion: true)
            state.oneHand = true
        }
        if state.settings.typingHand.other.letters.contains(ch) {
            forecast.clear()
            bar.hide()
            if let base = state.editBase {
                state.raw = base + state.raw.dropFirst(base.count)
            }
            flush(c, exact: true)
            state.literal = true; state.normal = true; state.oneHand = false
            return false
        }
        guard state.settings.typingHand.handles(ch) else {
            forecast.clear()
            // Commit the selected spelling and first hyphen as one replacement.
            // Passing the same key through can make the host finalize the
            // shorter marked preview. Leave the second hyphen to smart dashes.
            if str == "-", !state.raw.isEmpty, !state.literal,
                !state.normal || state.choice != nil || state.final != state.raw
            {
                bar.hide()
                state.prepareWordCommit()
                let word = state.final
                _ = finishChoice(.punctuation)
                state = state.afterMark(str)
                recent.removeAll()
                afterWordMark = true
                c.insertText(word + str, replacementRange: noRange)
                return true
            }
            // Pass quotes and the rest of a punctuation run to the editor.
            // A standalone --option stays literal.
            if !state.normal && ch.isPunctuation && !"@#_".contains(ch) {
                if !state.raw.isEmpty && !state.literal {
                    let next = state.afterMark(str)
                    let question = str == "." && state.endsDirectQuestion
                    flush(c, acceptCompletion: true)
                    state = next
                    afterWordMark = true
                    if question {
                        c.insertText("?", replacementRange: noRange)
                        return true
                    }
                    return false
                }
                // A dash separated by a space can follow one of our words.
                // Preserve literal --flags at the beginning of a field.
                let spacedDash =
                    str == "-" && state.raw.isEmpty && state.oneHand
                    && recent.last?.matches(c) == true
                if (followsWord || spacedDash) && state.raw.isEmpty {
                    state = Composer(settings: state.settings, oneHand: true)
                    afterWordMark = true
                    return false
                }
            }
            if str.rangeOfCharacter(from: .alphanumerics) != nil || "@#_-+".contains(ch) {
                flush(c, exact: true)
                state.literal = true
            } else {
                let normal = state.normal
                commitComposition(sender)
                state.normal = normal
                if ch == "'" { state.literal = true }
            }
            return false
        }
        if state.literal { return false }
        if state.raw.count >= 48 { flush(c, exact: true); state.literal = true; return false }
        if feedback?.draft?.selected == true { feedback?.track(.revise, input: state) }
        if state.raw.isEmpty {
            prepareSentence(c, replacingLetter: replacingLetter, continuingWord: !state.normal)
            feedback?.begin(state)
        } else {
            feedback?.draft?.quickRetry = false
        }
        // Some web editors expose the previous selection until the first
        // mark. Recheck once before decoding the next letter, never guessing
        // that a missing range means a new sentence.
        if state.raw.count == 1, !state.sentenceInitial, state.prefix.isEmpty,
            state.editBase == nil, state.endingStem == nil, !state.afterApostrophe,
            state.settings.caps != .off || state.normal
        {
            let mark = c.markedRange()
            if mark.location >= 0, mark.location < Int.max - 1024, mark.length == state.shown.utf16.count {
                prepareBoundary(c, at: mark.location, replacingLetter: false)
            }
        }
        state.append(str)
        if state.normal { state.reconsiderHand(requested: false) }
        if replacingLetter, !state.normal, state.endingStem == nil, state.raw.count == 1, ch.isLetter {
            state.offerEndings(after: "")
        }
        if state.normal, state.raw.count >= 4, state.engine.unknown(state.raw),
            state.final != state.raw || (state.raw.count >= 6 && state.readings.count > 3)
        {
            // Check before switching modes. Sentence case can make a raw
            // fallback look different from the physical keys afterwards.
            let needsDecode = state.final == state.raw
            state.prefix = ""
            state.normal = false
            state.oneHand = true
            if needsDecode { state.reevaluate() }
        }
        if forecast.context == state.prefix { state.consider(forecast.heads) }
        display(c)
        return true
    }
}

func verify() {
    var c = Composer()
    c.append("hillo"); precondition(c.shown == "hello"); precondition(c.finish(space: true) == "hello")
    c.append("ooulk"); precondition(c.finish(space: true) == "world")
    c.append("yypinj"); precondition(c.final == "typing")
    c.back(); precondition(c.shown == "typin")
    c.append("h"); precondition(c.finish(space: true) == "typing")
    c.normal = true; c.oneHand = false; c.append("hook"); precondition(c.finish(space: true) == "hook")
    c.append("hillo"); precondition(c.finish(space: true) == "hello")
    c = Composer(prefix: "okay can we do some more ", oneHand: true)
    for key in "opyimi.inh" { c.append(String(key)) }
    precondition(c.shown == "optimizing" && c.finish(space: true) == "optimizing")
    c = Composer(); c.settings.correction = .careful
    c.append("opyimi.inh"); precondition(c.finish(space: true) == "opyimi.inh")
    c = Composer(); c.append("ooulk"); c.cycle(); precondition(c.final == "world")
    precondition(c.finish(space: false, exact: true) == "ooulk")
    c = Composer(prefix: "its not ", oneHand: true)
    c.append("piuji"); precondition(c.shown == "perfe" && c.final == "perfect")
    precondition(c.finish(space: true) == "perfect")
    let prefix =
        "on the way home we took the long road along the river and stopped to watch the last of the light "
    c = Composer(prefix: prefix, oneHand: true)
    for key in "mo,i" { c.append(String(key)) }
    precondition(c.final == "move" && c.readings[3] == "voce" && c.presentation == .full)
    c.consider(["voce"], late: true); precondition(c.final == "move")
    c.consider(["voce"]); precondition(c.final == "voce")
    c.consider(["move"]); precondition(c.final == "move" && c.contextual)
    c.cycle(); c.consider(["move"]); precondition(c.final == "voce")
    c = Composer(prefix: prefix, oneHand: true); c.settings.correction = .careful
    c.append("mo,i"); precondition(c.final == "voce")
    c = Composer(prefix: prefix, normal: true); c.append("mo,i"); precondition(c.final == "mo,i")
    Engine.shared.decoder?.invokeMethod("setWords", withArguments: ["Voce"])
    c = Composer(prefix: prefix, oneHand: true); c.append("mo,i"); precondition(c.final == "Voce")
    Engine.shared.decoder?.invokeMethod("setWords", withArguments: ["Zerkalo"])
    c = Composer(); c.append("/iuk;lo"); precondition(c.finish(space: true) == "Zerkalo")
    print("Passed composition, hand switching, alternatives, typo and literal tests")
}

if CommandLine.arguments.contains("--test") { verify(); exit(0) }
let app = NSApplication.shared
#if CONTROLLER_TEST
    exerciseController()
    exit(0)
#else
    let identifier = Bundle.main.bundleIdentifier!
    let server = IMKServer(name: identifier + "_Connection", bundleIdentifier: identifier)
    _ = Engine.forHand((try? Settings.read().typingHand) ?? .right)
    app.run()

#endif
