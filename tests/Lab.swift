import Cocoa
import SwiftUI

var practiceFrames = [String: CGRect]()

func runChecks(_ app: AppDelegate) {
    // AppKit can finish activating after the first scheduled test callback.
    // Let the main queue process the key-window notification before sending input.
    let deadline = ProcessInfo.processInfo.systemUptime + 3
    func startWhenFocused() {
        if app.window.isKeyWindow {
            runPracticeChecks(app)
        } else if ProcessInfo.processInfo.systemUptime < deadline {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { startWhenFocused() }
        } else {
            print("FAILED Practice needs a focused test window on an active macOS desktop.")
            exit(1)
        }
    }
    app.show()
    startWhenFocused()
}

private func runPracticeChecks(_ app: AppDelegate) {
    let m = app.lab
    let w = app.window!
    func check(_ ok: Bool, _ text: String) {
        if !ok { print("FAILED", text); exit(1) }
    }
    func render(_ name: String, sheet: Bool = false) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
        let view = sheet ? w.attachedSheet!.contentView! : w.contentView!
        view.layoutSubtreeIfNeeded()
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: image)
        try! image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "build/lab-" + name + ".png"))
    }
    var eventTimes = [Double]()
    func keys(_ text: String) {
        for c in text {
            let e = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                characters: String(c), charactersIgnoringModifiers: String(c), isARepeat: false,
                keyCode: c == " " ? 49 : 4)!
            let start = ProcessInfo.processInfo.systemUptime
            w.sendEvent(e)
            eventTimes.append(1000 * (ProcessInfo.processInfo.systemUptime - start))
        }
    }
    func steady(_ name: String, _ baseline: [String: CGRect]) {
        render(name)
        check(
            baseline.count == 81 && practiceFrames.count == baseline.count,
            "all 78 keys, keyboard, action and field measured")
        for (key, frame) in baseline {
            check(
                practiceFrames[key] == frame,
                "\(name) moved \(key) from \(frame) to \(String(describing:practiceFrames[key]))")
            check(w.contentView!.bounds.contains(frame), "\(name) clipped \(key)")
        }
    }
    func clickEntry(_ fraction: CGFloat) {
        let entry = practiceFrames["entry"]!
        let point = NSPoint(
            x: entry.minX + entry.width * fraction, y: w.contentView!.bounds.height - entry.midY)
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: kind, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: w.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            w.sendEvent(event)
        }
    }
    m.lesson("and a")
    m.start()
    func shiftedSemicolon() {
        let e = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .shift,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
            characters: ":", charactersIgnoringModifiers: ";", isARepeat: false, keyCode: 41)!
        w.sendEvent(e)
    }
    shiftedSemicolon(); keys("nk "); shiftedSemicolon(); keys(" ")
    check(
        m.currentText == "And A" && m.results.keyScore == KeyScore(correct: 4, total: 4),
        "Shift-semicolon practices the A key \(m.currentText.debugDescription) \(m.results.keyScore) focus \(w.isKeyWindow)"
    )
    m.reset(); m.lesson("can"); m.start()
    let capitalC = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .shift,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
        characters: "<", charactersIgnoringModifiers: ",", isARepeat: false, keyCode: 43)!
    w.sendEvent(capitalC); keys(";n ")
    check(
        m.currentText == "Can" && m.results.keyScore == KeyScore(correct: 3, total: 3),
        "Shift comma scores as C")
    m.reset(); m.lesson(""); m.start()
    for hand in TypingHand.allCases {
        m.reset(); m.settings.hand = hand; m.lesson(""); m.start()
        let marks: [String: (String, UInt16)] = [
            ";": (":", 41), ",": ("<", 43), ".": (">", 47), "/": ("?", 44),
        ]
        let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        for letter in alphabet {
            let key = Composer.keys(for: letter.lowercased(), hand: hand)
            let (text, code) = marks[key] ?? (key.uppercased(), 4)
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .shift,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                characters: text, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
            w.sendEvent(event)
            if m.composer.final != String(letter) { m.press("⌘") }
            keys(" ")
        }
        check(
            m.currentText == alphabet.map { String($0) }.joined(separator: " "),
            "every Practice capital on " + hand.rawValue)
    }
    m.reset(); m.settings.hand = .right; m.lesson(""); m.start()
    keys("yypoj ")
    check(m.currentText == "yypoj", "Free typing preserves the default literal")
    m.press("⌫")
    check(
        m.currentText == "typoj" && m.composer.suggestions?.words.contains("typo") == true,
        "restore the readable draft in Free typing")
    m.press("⌫")
    keys(" ")
    check(m.currentText == "typo", "repair a reopened draft in Free typing")
    keys("yypoj")
    m.press("Esc")
    m.press("⌫")
    check(m.composer.shown == "yypoj", "reopen an explicit literal as written")
    m.settings.smartCaps = true
    m.reset(); m.lesson(""); m.start()
    keys("i il ")
    check(m.currentText == "I is", "Smart Caps only capitalizes the standalone pronoun")
    keys("hillo? ")
    check(m.currentText == "I is hello?", "question mark in Free typing")
    m.press("/", capital: true)
    check(m.composer.final == "Z", "Free typing keeps Z after spaces")
    keys("oom hillo. youui ")
    check(m.currentText.hasSuffix("Zoom hello. You're"), "Free typing sentence starts and apostrophes")
    m.settings.smartCaps = nil
    m.reset(); m.lesson(""); m.start()
    keys("lomonp")
    m.press("⌫")
    keys("i")
    check(Passage(m).choices?.words == ["lomoni", "someone", "somone"], "Free typing offers recovery")
    keys(" ")
    check(m.currentText == "lomoni", "Free typing keeps Space unchanged")
    m.reset(); m.lesson("someone"); m.start()
    keys("lomoni")
    check(
        Passage(m).targetIndex == 1 && Passage(m).choices?.words[1] == "someone",
        "Guided offers the same recovery")
    m.press("⌘"); keys(" ")
    check(m.currentText == "someone", "Guided accepts recovery only after selection")
    m.reset(); m.lesson(""); m.start()
    keys("koilny koiln’y ")
    check(m.currentText == "doesn't doesn’t", "contractions in Free typing")
    m.reset(); m.lesson(""); m.start()
    keys("mokil")
    check(m.composer.presentation != .hidden, "Free typing offers both endings")
    keys(" "); m.press("⌫"); m.press("⌫"); keys("l"); m.press("⌘"); keys(" ")
    check(m.currentText == "modes", "Free typing respects an edited ending")
    m.reset(); m.lesson(LabModel.passage)
    render("home")
    for state in KeyboardSetup.allCases {
        m.keyboard = state
        m.openSetup()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
        check(w.attachedSheet != nil && !m.running, "setup available without activating input source")
        render("setup-\(state)", sheet: true)
        m.showingSetup = false
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
        check(w.attachedSheet == nil, "dismiss setup and return to practice")
    }
    m.keyboard = .active
    check(NSApp.activationPolicy() == .regular, "visible in Dock while open")
    check(NSApp.appearance == nil, "default follows the Mac")
    m.settings.appearance = .dark
    render("dark")
    check(w.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua, "dark override")
    m.settings.appearance = .light
    render("light")
    check(w.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua, "light override")
    m.settings.appearance = .system
    render("system")
    clickEntry(0.92)
    check(m.running, "click blank space starts")
    let focus = m.focusRequest
    clickEntry(0.12)
    check(m.focusRequest > focus, "second click refocuses")
    keys(Composer.keys(for: "on the way home we took the long road along the river "))
    check(
        m.currentText == "on the way home we took the long road along the river",
        "guided passage (focused \(w.isKeyWindow), running \(m.running), words \(m.position))")
    render("river")
    keys(Composer.keys(for: "and stopped to watch the last of the light move across the water "))
    check(m.currentText == LabModel.passage, "full opening passage resolves")
    check(m.showingTest && !m.running && m.results.trials.count == 25, "final key opens test results")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
    render("results")
    for i in m.trials.indices {
        m.trials[i].duration = [1.2, 1.9, 1.1, 2.6, 1.5, 1.7, 2.1, 1.1, 1.3, 2.4][i % 10]
    }
    for (index, word) in [(5, "tool"), (11, "rider"), (20, "lift")] {
        m.trials[index].chosen = word
        m.trials[index].guess = word
    }
    let stats = m.results
    check(
        stats.speeds.count == 25 && stats.accuracy(false) == "88%" && stats.wpm != stats.rawWPM,
        "misses affect corrected speed")
    check(
        stats.speeds[5].wpm < stats.speeds[5].raw && stats.speeds[4].wpm == stats.speeds[4].raw, "speed series")
    check(stats.wpm == "29" && stats.rawWPM == "34" && stats.elapsed == "0:42", "speed and elapsed time")
    render("chart")
    m.retryTest()
    check(
        m.running && m.page == .practice && m.position == 0 && m.trials.count == 25,
        "retry starts fresh and preserves session")
    m.reset()
    m.lesson("hello world this is a test")
    render("warmup")
    let baseline = practiceFrames
    check(
        baseline["q"]!.minX < baseline["a"]!.minX && baseline["a"]!.minX < baseline["z"]!.minX,
        "staggered Mac rows")
    check(baseline["Space"]!.width > 5 * baseline["h"]!.width, "full-width Mac space bar")
    check(baseline["keyboard"]!.contains(baseline["⌫"]!), "delete within keyboard")
    check(NSApp.appearance == nil, "system override removed")
    check(!m.running && m.trials.isEmpty, "initially idle")
    m.press("h")
    check(m.steps.isEmpty, "no capture before start")
    m.start()
    steady("started", baseline)
    check(w.isKeyWindow, "test editor has focus")
    keys("h")
    check(m.onTrack && m.nextKey == "i", "correct prefix shows next key")
    steady("first", baseline)
    m.flash = "h"
    render("mirror")
    m.flash = ""
    keys("illo ")
    steady("committed", baseline)
    check(m.trials.first?.chosen == "hello", "physical keys")
    keys("ooulk")
    check(m.nextKey == "Space", "ready to submit")
    steady("live", baseline)
    m.pause()
    steady("paused", baseline)
    m.start()
    steady("resumed", baseline)
    keys(" yhil il ; yily ")
    render("complete")
    check(
        m.showingTest && !m.running && m.trials.count == 6 && m.results.accuracy(true) == "100%",
        "guided phrase")
    check(m.currentText == "hello world this is a test", "visible phrase")
    m.editLastWord()
    check(m.running && m.position == 5 && m.composer.final == "test", "edit after completion")
    keys(" ")
    check(m.showingTest && m.trials.count == 6, "commit corrected final word")
    m.lesson("adaptive typing"); m.start()
    keys(";k;pyi.i")
    m.press("⌘"); m.press("Space")
    check(
        m.trials.last?.guess == ";k;pyi.i" && m.trials.last?.chosen == "adaptive",
        "first guess preserved when corrected")
    keys("ypinh ")
    check(
        m.showingTest && m.results.accuracy(true) == "0%" && m.results.accuracy(false) == "50%",
        "only the latest test")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
    render("attempt")
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let scoped = try! decoder.decode(Report.self, from: m.data())
    check(
        scoped.trials.map(\.target) == ["adaptive", "typing"] && scoped.draft.isEmpty && scoped.intended == nil,
        "test export excludes earlier exercise")
    m.testScope = false
    check(
        m.misses == ["typing", "adaptive"] && m.results.accuracy(true) == "75%"
            && m.results.accuracy(false) == "88%", "aggregate scores")
    check(AttemptFilter.initial(for: m.results, session: false) == .missed, "test opens with misses")
    check(AttemptFilter.initial(for: m.results, session: true) == .all, "session keeps all attempts")
    check(
        AttemptFilter.initial(for: LabResults(trials: []), session: false) == .all,
        "never default to empty misses")
    check(AttemptFilter.missed.rows(in: m.trials, newestFirst: true).map(\.target) == ["typing"], "miss filter")
    check(
        AttemptFilter.recovered.rows(in: m.trials, newestFirst: true).map(\.target) == ["adaptive"],
        "recovered filter")
    let report = try! decoder.decode(Report.self, from: m.data())
    check(
        report.trials.count == 8 && report.trials[6].steps.map(\.key).contains("⌘")
            && report.trials[6].steps.count == 10, "JSON trace")
    m.settings.appearance = .dark
    for page in [Page.results, .typing, .exercises, .rules, .words] { m.page = page; render(page.rawValue) }
    m.back()
    check(m.page == .rules, "back to rules")
    m.forward()
    check(m.page == .words, "forward to dictionary")
    m.settings.appearance = .system
    m.lesson(""); m.start(); keys("piuji ")
    check(m.page == .practice && m.running && !m.showingTest, "free typing stays open")
    check(m.trials.last?.chosen == "perfect" && m.trials.last?.saved == 2, "saved keys")
    m.press("⌫"); check(m.composer.final == "perfect" && m.trials.count == 8, "backspace across word")
    m.press("⌫"); check(m.composer.shown == "perfec", "shorten")
    app.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
    let count = m.steps.count
    m.press("i")
    check(!m.running && m.steps.count == count, "pause on blur")
    m.start(); m.page = .rules; m.press("l")
    check(!m.running && m.steps.count == count, "settings never traced")
    m.reset()
    check(m.steps.isEmpty && m.trials.isEmpty, "clear")
    m.saveTests = true
    m.lesson("")
    m.forgetCorrections()
    render("free-idle")
    m.start()
    func chooseTaxi(_ prefix: String = "") {
        keys(prefix + "y;,i")
        guard let index = m.composer.readings.dropFirst(2).firstIndex(of: "taxi") else {
            check(false, "taxi offered"); return
        }
        m.pick(index)
        m.press("Space")
    }
    chooseTaxi("a")
    check(m.freeCorrections == 0, "a key from the other hand excludes the whole word")
    chooseTaxi()
    check(m.freeCorrections == 1, "one selected substitution")
    m.press("⌫")
    check(m.freeCorrections == 0 && m.settings.practiceCounts == nil, "reopening withdraws the correction")
    m.press("Space")
    keys("y;,i ")
    check(m.freeCorrections == 0, "no self-training on defaults")
    m.setTarget("taxi", for: m.trials.last!.id)
    check(m.freeCorrections == 1, "a target supplies a training label")
    chooseTaxi()
    check(m.settings.activeProfile?.substitutions["x,"] == nil, "wait for repeated slips")
    chooseTaxi()
    check(
        m.freeCorrections == 3 && m.settings.activeProfile?.substitutions["x,"] != nil,
        "practice teaches repeated slips")
    render("free-learning")
    keys("ni")
    let prePreview = (m.past, m.composer.raw, m.trials.count, m.settings)
    m.previewProfile()
    check(m.previewingProfile && !m.running && m.page == .practice, "preview pauses in place")
    m.previewingProfile = false; m.closePreview()
    check(
        m.running && prePreview == (m.past, m.composer.raw, m.trials.count, m.settings),
        "preview keeps draft, settings, attempts and navigation")

    let snapshot = try! JSONEncoder().encode(m.settings)
    let restored = try! JSONDecoder().decode(Settings.self, from: snapshot)
    check(
        restored.activeProfile?.substitutions["x,"] != nil
            && !String(decoding: snapshot, as: UTF8.self).contains("taxi"),
        "profile survives relaunch without words")
    keys(",y ")
    check(m.trials.last?.chosen == "next", "correction transfers to a different word immediately")
    m.forgetCorrections()
    check(m.freeCorrections == 0 && m.settings.activeProfile == nil, "forget clears practice counts")
    m.settings.learn = false
    chooseTaxi()
    check(m.freeCorrections == 0 && m.settings.practiceCounts == nil, "disabled learning")
    m.settings.learn = true
    m.reset()
    m.start(); keys("y;,"); m.press("⌫"); keys(".i ")
    check(m.freeCorrections == 1, "single deliberate backspace and retype")
    m.forgetCorrections()
    m.reset()
    m.saveTests = false
    m.settings.useLearnedCorrections = false
    for _ in 0..<3 { m.lesson("taxi"); m.start(); keys("y;,i ") }
    check(
        m.settings.activeProfile == nil && m.settings.practiceCounts?["Right"]?.count == 3,
        "learn corrections with assistance disabled")
    m.settings.useLearnedCorrections = true
    check(m.settings.activeProfile?.substitutions["x,"] != nil, "guided learning without History")
    m.forgetCorrections()
    for n in 1...3 {
        m.lesson(""); m.start(); keys("mokil")
        check(m.composer.final == "model", "no preference before three explicit choices")
        m.pick(m.composer.readings.dropFirst(2).firstIndex(of: "modes")!)
        m.press("Space")
        check(m.settings.practiceCounts?["Right"]?.count == n, "one vote per exact pick")
    }
    m.press("⌫")
    check(m.settings.practiceCounts?["Right"]?.count == 2, "reopening retracts the vote")
    m.lesson(""); m.start(); keys("mokil")
    m.pick(m.composer.readings.dropFirst(2).firstIndex(of: "modes")!)
    m.press("Space")
    m.lesson(""); m.start(); keys("mokil")
    check(m.composer.final == "modes", "personal reading after three picks")
    m.settings.useLearnedCorrections = false
    m.lesson(""); m.start(); keys("mokil")
    check(m.composer.final == "model", "disable assistance without erasing votes")
    m.settings.useLearnedCorrections = true
    m.forgetCorrections(); m.reset()
    m.lesson("taxi"); m.start(); keys("y;"); m.pause(); m.settings.learn = false
    m.settings.learn = true; m.start(); keys(",i ")
    check(m.settings.practiceCounts == nil, "paused learning cannot train on a resumed test")
    check(
        !PracticeSlip.missingRepeat(typed: Array("hil"), expected: Array("hill")),
        "an accepted prefix is not a missed repeat")
    check(
        PracticeSlip.missingRepeat(typed: Array("ou"), expected: Array("ouu"), accepted: false),
        "an unfinished repeated key in a guided miss is evidence")
    check(
        PracticeSlip.missingRepeat(typed: Array("ouk"), expected: Array("oouk")),
        "work is missing a repeated physical key")
    m.reset()
    m.saveTests = true
    m.lesson(""); m.start(); keys("pun,u;yion. ")
    check(m.trials.first?.chosen == "punctuation.", "Lab retains punctuation after repairs")
    check(!FileManager.default.fileExists(atPath: m.reportsFolder.path), "no automatic free typing archive")
    check(m.running && m.freeCorrections == 0, "free typing needs no manual save and ignores guesses")
    m.lesson("hello")
    m.start()
    keys("hillo ")
    let guidedOnly = try! decoder.decode(Report.self, from: m.data())
    check(guidedOnly.trials.map(\.chosen) == ["hello"] && m.trials.count == 2, "test export omits free typing")
    let file = m.exported!
    m.testScope = false
    check(m.exported == nil, "session excludes the saved test link")
    m.testScope = true
    m.page = .exercises; m.page = .results
    check(m.exported == file, "report link survives navigation and scope changes")
    let saved = try! decoder.decode(Report.self, from: Data(contentsOf: file))
    check(
        saved.test?.passage == "hello" && saved.trials.count == 1 && saved.trials[0].steps.count == 6
            && saved.draft.isEmpty, "guided archive has full trace")
    check(saved.test?.keyScore == KeyScore(correct: 5, total: 5), "saved key counts")
    check(m.results.keyScore == KeyScore(correct: 5, total: 5), "guided scope")
    m.testScope = false
    check(m.results.keyScore == KeyScore(correct: 5, total: 5), "free typing excluded from session key score")
    m.testScope = true
    m.editLastWord()
    check(SavedTest.read(file) != nil, "previous save remains until an edit completes")
    keys(" ")
    check(m.exported == file && SavedTest.files(in: m.reportsFolder).count == 1, "edit replaces the same save")
    check(SavedTest.read(file)?.inputs?.contains(where: { $0.key == "Edit" }) == true, "revised trace saved")
    m.retryTest()
    keys("hillo ")
    check(
        file != m.exported && FileManager.default.fileExists(atPath: file.path), "retry preserves prior report")
    m.saveTests = false
    m.retryTest()
    keys("hillo ")
    check(m.exported == nil, "disable autosave")
    m.reset()
    func waitForFinish(_ seconds: Double) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    }
    m.lesson("should"); m.start(); keys("houlk ")
    check(m.results.keyScore == KeyScore(correct: 5, total: 6), "missing initial costs one key")
    m.lesson("save"); m.start(); keys("l;mi ")
    check(m.results.keyScore == KeyScore(correct: 4, total: 4), "word ambiguity is not a physical error")
    m.lesson("move"); m.start(); keys("mo,i ")
    check(m.results.keyScore == KeyScore(correct: 3, total: 4), "a repaired key still counts as a slip")
    m.lesson("perfect"); m.start(); keys("piuji ")
    check(m.results.keyScore == KeyScore(correct: 5, total: 5), "completion credits only typed keys")
    m.lesson("can"); m.start(); keys(","); m.press("⇧"); keys(";n ")
    check(
        m.currentText == "Can" && m.results.keyScore == KeyScore(correct: 3, total: 3),
        "capital shortcut is unscored")
    m.lesson("hello"); m.start(); keys("bhillo ")
    check(m.results.keyScore == KeyScore(correct: 5, total: 6), "ignored off-hand keys count once")
    m.lesson("hello"); m.start(); keys("hiillo ")
    check(m.results.keyScore == KeyScore(correct: 5, total: 6), "extra letter costs one key")
    m.reset()
    m.lesson("water"); m.start(); keys("o;yiu")
    let typedAt = m.steps.last!.ms
    waitForFinish(0.8)
    check(m.showingTest && m.trials.last?.chosen == "water", "water finishes without trailing Space")
    check(abs(m.trials.last!.duration - Double(typedAt) / 1000) < 0.02, "automatic wait excluded from speed")
    let automatic = try! decoder.decode(Report.self, from: m.data())
    check(automatic.inputs?.map(\.key) == ["o", ";", "y", "i", "u"], "automatic finish has no phantom input")
    m.lesson("water"); m.start(); keys("hillo")
    waitForFinish(1.4)
    check(m.showingTest && m.trials.last?.finalHit == false, "incorrect word still ends test")
    m.lesson("right move the box now"); m.start()
    keys("uihj")
    check(
        Passage(m).segments.first { $0.tone == .miss }?.text == "j",
        "a wrong fourth key must not turn the three correct keys red")
    m.press("⌫")
    check(
        m.onTrack && m.matchedKeys == 3 && m.nextKey == "h" && m.visibleDraft == "rig"
            && !Passage(m).segments.contains { $0.tone == .miss },
        "deleting a slip restores the correct Guided prefix")
    render("right-edited")
    keys("hy ")
    check(m.trials.last?.chosen == "right", "complete the word after an edit")
    m.lesson("inside the cave now")
    m.start(); keys(Composer.keys(for: "inside the cave"))
    check(m.composer.engine.hasBaseModel && m.composer.final == "cave", "bundled phrase in Practice")
    m.lesson("cave"); m.start(); keys(",;mi")
    waitForFinish(1.4)
    check(
        m.running && m.composer.final == "came" && m.alternativeTarget != nil,
        "an exact mirror collision waits for a choice")
    render("cave")
    check(!Passage(m).segments.contains { $0.tone == .miss }, "a mirror collision is not a key error")
    func passageView(_ root: NSView) -> PassageText? {
        if let text = root as? PassageText { return text }
        for child in root.subviews {
            if let found = passageView(child) { return found }
        }
        return nil
    }
    func verifyAnchor(_ title: String) -> SuggestionSurface {
        guard let view = passageView(w.contentView!), let row = view.choiceRow else {
            fatalError("Missing " + title)
        }
        check(
            view.visibleRect.contains(row.frame),
            "visible choices for \(title) \(view.visibleRect) \(row.frame) document \(view.frame)")
        if m.exercise.isEmpty || title == "cave" {
            check(row.frame.minY == view.caret.frame.maxY + 6, "below caret for " + title)
        } else {
            check(!row.frame.intersects(view.caret.frame), "clear of active line for " + title)
        }
        check(
            row.frame.minX <= view.caret.frame.midX && row.frame.maxX >= view.caret.frame.midX,
            "aligned with word for " + title)
        return row
    }
    let choices = verifyAnchor("cave")
    check(choices.addButton?.title == "+", "Guided has Add word")
    guard let button = choices.buttons.first(where: { $0.title == "cave" }) else {
        fatalError("Missing cave button")
    }
    let pt = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
    check(w.contentView!.hitTest(pt) === button, "click reaches the choice")
    func mouse(_ kind: NSEvent.EventType) -> NSEvent {
        NSEvent.mouseEvent(
            with: kind, location: pt, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    NSApp.postEvent(mouse(.leftMouseUp), atStart: true)
    w.sendEvent(mouse(.leftMouseDown))
    check(m.composer.final == "cave", "clicking cave selects the alternative")
    keys(" ")
    check(m.showingTest && m.trials.last?.chosen == "cave" && m.trials.last?.guess == "came", "cave on Space")
    m.lesson("cave now"); m.start(); keys(",;mi ")
    check(Passage(m).segments.first?.tone == .miss, "a committed wrong word still counts as a miss")
    m.lesson("cave"); m.start(); keys(",;mi")
    m.press("⌘"); keys(" ")
    check(m.showingTest && m.trials.last?.chosen == "cave", "Command then Space accepts cave")
    m.lesson("inside the cave " + String(repeating: "next word ", count: 12))
    m.start(); keys(Composer.keys(for: "inside the cave"))
    render("cave-wrapped")
    let wrapped = verifyAnchor("wrapped exercise")
    let passage = passageView(w.contentView!)!
    let layout = passage.layoutManager!
    var lineRange = NSRange()
    _ = layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: &lineRange)
    let nextLine = layout.lineFragmentRect(forGlyphAt: NSMaxRange(lineRange), effectiveRange: nil)
    check(
        !wrapped.frame.intersects(nextLine.offsetBy(dx: 0, dy: passage.textContainerOrigin.y)),
        "first-line choices leave the next line readable")
    // The screenshot showed a full line of blank space after the active row.
    m.lesson(
        "the lights went down and the crowd fell silent somewhere behind the curtain a single voice began to sing"
    )
    m.start(); keys(Composer.keys(for: "the lights went down and the crowd fell silent ") + "l")
    render("spacing")
    func linePositions() -> [CGFloat] {
        var tops = [CGFloat]()
        layout.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: layout.numberOfGlyphs)) {
            rect, _, _, _, _ in tops.append(rect.minY)
        }
        check(
            tops.count >= 3 && abs((tops[2] - tops[1]) - (tops[1] - tops[0])) < 1,
            "even spacing with and without choices \(tops)")
        return tops.map { $0 - passage.visibleRect.minY }
    }
    check(passage.choiceRow == nil, "no choices after the first key")
    let initialLines = linePositions()
    keys("omi"); render("spacing-open")
    let middle = verifyAnchor("middle line")
    check(middle.frame.maxY <= passage.caret.frame.minY, "cover only earlier text")
    check(linePositions() == initialLines, "opening choices keeps passage still")
    m.press("⌫"); m.press("⌫"); m.press("⌫")
    render("spacing-closed")
    check(passage.choiceRow == nil && linePositions() == initialLines, "closing choices keeps passage still")
    m.lesson("water"); m.start(); keys("o;yi")
    waitForFinish(1.4)
    check(!m.done, "short draft stays editable")
    m.press("Return")
    check(m.showingTest, "early finish")
    m.lesson("water"); m.start(); keys("o;yiu"); m.pause()
    waitForFinish(0.8)
    check(!m.done && !m.running, "blur cancels pending finish")
    m.start(); m.press("⌫"); waitForFinish(0.8)
    check(!m.done, "backspace cancels pending finish")
    m.lesson("move across"); m.start()
    keys("mo,")
    check(m.keyCorrection == "V is on M" && m.nextKey == "m", "show mirrored correction at first mismatch")
    check(
        Passage(m).segments.first { $0.tone == .miss }?.text == "," && Passage(m).text == "mo,e across",
        "only underline the slip and retain the rest of the word")
    render("move-hint")
    keys("i ")
    let firstGuess = m.trials.last!.guess
    for _ in 0..<5 { m.press("⌫") }
    keys("momi ;,uoll ")
    check(
        m.results.trials.first?.guess == firstGuess && m.results.trials.first?.chosen == "move",
        "original guess preserved after retry")
    let retry = try! decoder.decode(Report.self, from: m.data())
    check(retry.trials[0].keyScore == KeyScore(correct: 4, total: 8), "reopen is not a deletion")
    check(
        retry.inputs?.filter { $0.key == "⌫" }.count == 5 && retry.inputs?.count == 22, "reopened keys retained"
    )
    m.reset()
    m.lesson(""); m.start(); keys("mokil")
    m.composer.settings.panels = .manual
    check(Passage(m).choices == nil, "on demand hides choices")
    m.press("⌘")
    check(Passage(m).choices != nil && m.composer.final == "model", "reveal without cycling")
    m.press("⌘")
    check(m.composer.final == "modes", "second tap cycles")
    m.reset()
    m.lesson("the light another word"); m.start()
    keys(Composer.keys(for: "the light "))
    keys("mo,"); m.press("⌫"); keys(",i")
    check(
        m.composer.final == "move" && m.composer.readings[3] == "voce",
        "neighbor repair after deletion without target hint")
    check(m.composer.presentation == .full, "keep both readings visible")
    m.composer.settings.panels = .manual
    check(Passage(m).choices != nil, "editing keeps choices visible even on demand")
    m.press("⌘")
    check(m.composer.final == "voce", "one thumb tap cycles an already visible edit")
    m.pick(2)
    keys(" ")
    check(m.trials.last?.steps.last?.forecastHeads != nil, "guided forecast recorded")
    let progress = m.position
    m.newPassage()
    check(
        m.pendingLesson != nil && !m.running && m.position == progress, "protect unfinished test between words")
    m.pendingLesson = nil
    m.start()
    check(m.position == progress && m.target == "word", "cancel keeps the next word")
    var attempt = m.trials.last!
    attempt.target = "move"  // The decoder test above deliberately used another target.
    check(
        attempt.inputAnalysis.slips == ["m", "m"] && LabResults(trials: [attempt]).missedKeys.first?.0 == "m",
        "track intended key, not all deleted letters")
    var prediction = attempt
    prediction.steps = []
    check(prediction.keyScore.label == "—", "predicted whole words have no key score")
    check(
        attempt.keyScore == KeyScore(correct: 3, total: 5),
        "erased wrong letter counts once, selection is unscored")
    var selection = attempt
    selection.steps = Array(selection.steps.prefix(2))
    var thumb = selection.steps[1]
    thumb.ms += 1100; thumb.key = "⌘"
    selection.steps.append(thumb)
    check(selection.inputAnalysis.hesitations.isEmpty, "choosing a suggestion is not hesitation")
    m.reset()
    m.trials = (0..<499).map { i in
        var trial = attempt; trial.id = UUID()
        trial.duration = 1.2 + Double(i % 4) * 0.25
        if i % 5 == 2 { trial.chosen = "voce" }
        return trial
    }
    m.lesson("hello world"); m.start(); keys("hillo ooulk ")
    check(
        m.showingTest && m.trials.count == 501 && m.results.trials.count == 2,
        "finish the test across the history limit")
    m.testScope = false
    check(
        SpeedChart(samples: m.results.speeds, session: true, inspect: { _ in }).compact, "quiet session graph")
    check(PageSlice(m.results.trials.count, page: 41).indices == 492..<501, "last attempts page")
    render("long-session")
    m.reset()
    var config = Settings()
    m.lesson("")
    m.focusPractice()
    keys("hillo ooulk yhil il ")
    check(m.currentText == "hello world this is", "free typing retains accepted words")
    render("free")
    m.page = .results; render("free-results"); m.page = .practice; m.start()
    m.press("⌫"); m.press("⌫"); m.press("⌫"); m.press("⌫")
    check(m.position == 2 && m.composer.final == "this", "reopen two previous words")
    m.reset()
    m.focusPractice()
    func tapModifier(_ code: UInt16, _ flag: NSEvent.ModifierFlags) {
        for flags in [flag, []] {
            w.sendEvent(
                NSEvent.keyEvent(
                    with: .flagsChanged, location: .zero, modifierFlags: flags,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
                    characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!)
        }
    }
    m.startRecording()
    check(m.recording != nil, "explicit recording starts in Free typing")
    keys("hillo "); tapModifier(54, .command)
    m.press("⌫")
    m.pause()
    check(m.recording == nil, "pause ends recording")
    let recording = try! String(contentsOf: m.lastRecording!, encoding: .utf8)
    let replayRows = recording.split(separator: "\n").map {
        try! JSONSerialization.jsonObject(with: Data($0.utf8)) as! [String: Any]
    }
    check(replayRows.filter { $0["action"] as? String == "keyDown" }.count == 6, "physical event coverage")
    check(
        replayRows.contains { $0["accepted"] as? String == "hello" }
            && replayRows.last?["action"] as? String == "stop", "acceptance and stop")
    check(
        replayRows.allSatisfy { $0["ms"] != nil }
            && replayRows.contains { $0["action"] as? String == "modifier" },
        "monotonic timestamps and modifiers")
    print("Local Free typing event recording and stop passed")
    m.reset(); m.focusPractice()
    let previousPanel = m.settings.panels
    m.settings.panels = .full
    m.reset(); m.start(); keys("miu,il")
    let addChoiceCount = m.composer.liveChoices!.words.count
    for _ in 0..<addChoiceCount { tapModifier(54, .command) }
    check(m.entry.phase == .cycling, "Command reaches Add word in Free typing")
    tapModifier(54, .command)
    check(m.entry.phase == .idle && m.composer.liveChoices?.selected == 0, "Command wraps after Add word")
    for _ in 0..<addChoiceCount { tapModifier(54, .command) }
    keys(" ")
    check(m.entry.phase == .editing && m.position == 0, "Space opens editor in Free typing")
    m.press("Esc")
    m.reset(); m.start(); keys("miu,il")
    w.sendEvent(
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
            characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48)!)
    check(m.entry.phase == .focused, "Free typing focuses Add word")
    tapModifier(54, .command)
    keys("Vercel")
    render("dictionary-entry")
    check(m.entry.word == "Vercel", "literal input with both hands")
    tapModifier(54, .command)
    check(m.currentText == "Vercel" && m.vocabulary == "Vercel\n" && !m.dirty, "saved in Free typing")
    m.reset(); m.start()
    m.press("m", capital: true); m.press(",", capital: true)
    check(Passage(m).choices?.entry != nil && m.composer.final == "MC", "acronym keeps plus in Practice")
    tapModifier(54, .command); tapModifier(54, .command)
    check(m.entry.phase == .cycling, "Command reaches plus for MC")
    keys(" "); keys("VM"); tapModifier(54, .command)
    check(m.currentText == "VM" && m.vocabulary.contains("VM\n"), "replace acronym in Free typing")
    check(m.trials.last?.raw == "m," && m.trials.last?.guess == "MC", "retain actual Practice input")
    m.lesson("hello"); m.start(); keys("hillo")
    m.pick(WordEntry.add)
    waitForFinish(0.8)
    check(m.entry.phase == .editing && m.running && m.position == 0, "Guided waits for the spelling field")
    keys("Hello"); tapModifier(54, .command)
    check(m.done && m.trials.last?.chosen == "Hello", "Guided accepts an explicit spelling")
    m.lesson("")
    try? FileManager.default.removeItem(at: m.testDictionary)
    m.composer.engine.applyVocabulary("")
    m.settings.panels = previousPanel
    m.reset(); m.start()
    keys("hillo"); tapModifier(61, .option)
    check(m.pad != nil && m.hasDraft, "Option opens the pad without accepting")
    render("numbers")
    keys("n ")
    check(m.currentText == "hello!" && m.pad == nil, "one-shot punctuation")
    tapModifier(61, .option); keys("yu."); m.press("⌫"); keys(".i")
    check(m.currentText == "hello! 12.3", "decimal editing")
    keys(" "); m.press("⌫"); m.press("⌫")
    check(m.currentText == "hello! 12.", "reopen number and erase one digit")
    keys("4 ")
    check(m.currentText == "hello! 12.4", "physical digit")
    m.tapKey("⌥"); m.tapKey("u"); tapModifier(60, .shift)
    check(m.pad?.page == 1, "Shift switches pages")
    render("symbols")
    keys("lio ")
    check(m.currentText == "hello! 12.4 2:34", "time")
    keys("koiln"); tapModifier(61, .option); keys("my ")
    check(m.currentText.hasSuffix("doesn't") && m.freeCorrections == 0, "contraction excluded from training")
    m.tapKey("⌥"); m.press("Esc")
    check(m.pad == nil, "dismiss without adding a character")
    m.reset()
    m.focusPractice()
    keys("hil")
    render("pages")
    let page = verifyAnchor("paged choices")
    let pager = page.subviews.compactMap { $0 as? NSButton }.first { $0.toolTip == "Next page of choices" }
    pager?.performClick(nil)
    check(m.composer.choice == 6, "click page number to reach fifth choice")
    m.reset(); m.focusPractice()
    keys("hillo...hillo ")
    check(m.currentText == "hello...hello", "free typing resumes after an ellipsis")
    m.reset(); m.focusPractice()
    keys("hillo.h"); m.press("⌫"); m.press("⌫")
    check(m.currentText == "hello", "delete through a period without a dead key")
    m.reset(); m.focusPractice()
    keys("hillo--hillo ")
    let dash = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [.option, .shift],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
        characters: "—", charactersIgnoringModifiers: "_", isARepeat: false, keyCode: 27)!
    keys("hillo"); w.sendEvent(dash); keys("hillo ")
    check(
        m.currentText == "hello--hello hello—hello", "free typing resumes after double hyphen and Option dash")
    m.reset(); m.focusPractice()
    for _ in 0..<15 { keys("hillo ooulk yhil il ; yily ") }
    keys("ooulk")
    render("scroll")
    _ = verifyAnchor("scrolled draft")
    check(
        m.currentText.count > 120 && Passage(m).text.hasPrefix(m.currentText),
        "full passage beyond decoder context")
    for _ in 0..<4 {
        m.expanded.toggle()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.4))
        render(m.expanded ? "expanded" : "scroll")
        _ = verifyAnchor(m.expanded ? "expanded draft" : "collapsed draft")
    }
    m.reset()
    let samples = eventTimes.sorted()
    print(
        "Key dispatch in ms", samples.count, "median", samples[samples.count / 2], "p95",
        samples[samples.count * 95 / 100], "max", samples.last!)
    check(w.contentMinSize == NSSize(width: 940, height: 654), "window minimum preserved \(w.contentMinSize)")
    w.setContentSize(NSSize(width: 940, height: 654))
    m.lesson("perfect adaptive functionality optimizations")
    render("small")
    check(w.contentView!.bounds.size == NSSize(width: 940, height: 654), "minimum window measured")
    let small = practiceFrames
    m.start()
    keys("p")
    steady("small-live", small)
    m.requestLesson("")
    check(
        m.pendingLesson?.text == "" && !m.running && m.composer.raw == "p",
        "switch must preserve draft until confirmed")
    m.pendingLesson = nil
    check(m.composer.raw == "p" && m.steps.count == 1, "cancel keeps word")
    m.lesson("")
    m.start()
    keys("ooulk")
    let optionDown = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .option,
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil,
        characters: "\u{f701}", charactersIgnoringModifiers: "\u{f701}", isARepeat: false, keyCode: 125)!
    w.sendEvent(optionDown)
    check(m.composer.final == "world" && m.steps.last?.key == "⌥↓", "Option Down cycles")
    steady("small-free", small)
    _ = verifyAnchor("compact window")
    tapModifier(61, .option)
    steady("small-numbers", small)
    tapModifier(60, .shift)
    steady("small-symbols", small)
    m.press("Esc")
    check(m.composer.final == "world", "pad keeps the selected word")
    keys(String(repeating: "l", count: 43))
    steady("small-long", small)
    m.reset()
    config.rules = [AppRule(id: "test.editor", name: "Editor", correction: .disabled, prediction: .off)]
    let url = URL(fileURLWithPath: "build/test-settings.json")
    try! config.save(to: url)
    let copy = try! Settings.read(from: url)
    check(
        copy.forApp("test.editor").correction == .disabled && copy.forApp("other").correction == .balanced,
        "per-app preferences")
    let savedOptions = m.settings
    let damagedURL = m.reportsFolder.appending(path: "preferences-test.json")
    check(Settings.keyboard(for: nil, from: damagedURL).correction == .balanced, "first launch")
    try! config.save(to: damagedURL)
    let validPrefs = try! Data(contentsOf: damagedURL)
    let damaged = Data("{".utf8)
    try! damaged.write(to: damagedURL)
    let bypass = Settings.keyboard(for: "test.editor", from: damagedURL)
    check(bypass.correction == .disabled && bypass.prediction == .off, "unreadable rules bypass all input")
    m.readSettings(from: damagedURL)
    check(m.settingsUnavailable && !m.running, "show recovery and pause")
    check(
        (try? config.save(to: damagedURL)) == nil && (try? Data(contentsOf: damagedURL)) == damaged,
        "prevent overwriting unreadable settings")
    try! validPrefs.write(to: damagedURL)
    m.readSettings(from: damagedURL)
    check(
        !m.settingsUnavailable && m.settings.forApp("test.editor").correction == .disabled,
        "retry reloads exclusions")
    check(Settings.keyboard(for: "other", from: damagedURL).correction == .balanced, "restore other apps")
    m.settings = savedOptions
    let lines = PracticeDeck.pairs.flatMap(\.lines)
    check(Set(lines).count == 200 && lines.count == 200, "unique practice library")
    var unavailable = Set<String>()
    for pair in PracticeDeck.pairs {
        check(pair.lines.count == 2, "two sentences per scene")
        for passage in [pair.lines.joined(separator: " "), pair.lines[1]] {
            var c = Composer()
            for word in passage.split(separator: " ").map(String.init) {
                check(word.allSatisfy { $0.isASCII && $0.isLowercase && $0.isLetter }, "only guided keys")
                for key in Composer.keys(for: word) { c.append(String(key)) }
                if let index = c.readings.dropFirst(2).firstIndex(where: { $0.lowercased() == word }) {
                    c.choice = index
                } else {
                    unavailable.insert(word)
                }
                _ = c.finish(space: true)
            }
        }
    }
    check(unavailable.isEmpty, "unreachable exercise words \(unavailable.sorted())")
    var stream = PracticeDeck()
    for mode in CollectionMode.allCases {
        for length in PracticeDeck.lengths {
            let sample = stream.draw(mode, length: length)
            check(
                sample.ids.allSatisfy {
                    mode == .adaptive || mode == .mix || PracticeDeck.pairs[$0].mode == mode
                }, "category filter")
            check(
                sample.ids.count == (length + 1) / 2 && Set(sample.ids).count == sample.ids.count,
                "length and distinct pairs")
            if length == 1 { check(lines.contains(sample.text), "single sentence") }
            stream.accept(sample)
            check(stream.mode == mode && stream.length == length, "selection persists on next draw")
        }
    }
    var rotation = PracticeDeck(), seen = Set<String>()
    for _ in 0..<100 {
        let next = rotation.draw(.mix)
        check(seen.insert(next.text).inserted, "no repeats before exhaustion")
        rotation.accept(next)
    }
    check(!rotation.draw(length: 4).text.isEmpty, "restart exhausted deck")
    var singles = PracticeDeck()
    for _ in 0..<50 {
        let next = singles.draw(.messages, length: 1)
        check(seen.insert(next.text).inserted, "rotate through every single sentence")
        singles.accept(next)
    }
    m.saveTests = true
    m.lesson("move"); m.start(); keys("hillo ")
    var adaptive = PracticeDeck()
    adaptive.restore(from: m.reportsFolder)
    check(
        adaptive.focus.first == "move" && adaptive.draw().text.split(separator: " ").contains("move"),
        "restore missed word from local reports")
    m.saveTests = false
    let previous = m.exercise, history = m.trials.count
    m.nextTest()
    check(
        m.exercise != previous && m.page == .practice && m.running && m.trials.count == history,
        "next test keeps results")
    keys("o")
    m.newPassage(.stories, length: 4)
    check(
        m.pendingLesson?.mode == .stories && m.composer.raw == "o" && m.deck.mode != .stories,
        "cancel keeps text and mode")
    m.select(m.pendingLesson!)
    check(
        m.collection == .stories && m.deck.length == 4 && !m.running && m.expanded,
        "long passage starts expanded")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
    render("collection")
    for key in PracticeDeck.layout(.left).joined() {
        let drill = adaptive.drill(key).text.split(separator: " ")
        check(
            drill.count == 8 && drill.allSatisfy { Composer.keys(for: String($0), hand: .left).contains(key) },
            "left drill for \(key)")
    }
    for key in PracticeDeck.rows.flatMap({ $0 }) {
        let words = adaptive.drill(key).text.split(separator: " ").map(String.init)
        check(
            Set(words).count == 8 && words.allSatisfy { Composer.keys(for: $0).contains(key) },
            "eight distinct words for \(key)")
    }
    for word in Set(PracticeDeck.targets.values.flatMap({ $0 })) {
        var c = Composer()
        for key in Composer.keys(for: word) { c.append(String(key)) }
        check(
            c.readings.dropFirst(2).contains { $0.lowercased() == word },
            "drill word must be selectable: \(word)")
    }
    m.reset()
    m.lesson("hello world")
    m.expanded = false
    m.settings.hand = .left
    check(m.keyHint == "gessw", "left-hand hints refresh on a settings change")
    render("left")
    check(practiceFrames["g"] != nil, "left-hand guide is available")
    m.flash = "c"; render("mirror-left"); m.flash = ""
    m.start()
    keys("f")
    m.press("⌫")
    keys("gessw wwrsd ")
    check(
        m.showingTest && m.currentText == "hello world",
        "left-handed completion: \(m.page) text=\(m.currentText), key=\(w.isKeyWindow), position=\(m.position), running=\(m.running)"
    )
    check(m.results.keyScore == KeyScore(correct: 10, total: 11), "weighted left-hand score with correction")
    check(m.currentTrials.first?.inputAnalysis.slips == ["g"], "left-handed mistake analysis")
    m.settings.hand = .right
    m.reset()
    m.lesson("watch the light move across the water")
    m.start()
    keys(Composer.keys(for: "watch the "))
    keys("lihjy ")
    keys(Composer.keys(for: "move across the water "))
    check(m.showingTest, "synthetic history ready")
    var sample = try! decoder.decode(Report.self, from: m.data())
    let archiveEncoder = JSONEncoder()
    archiveEncoder.dateEncodingStrategy = .iso8601
    for i in 0..<4 {
        for j in sample.trials.indices {
            sample.trials[j].duration = Double(5 - i) * 0.44 + Double(j % 3) * 0.15
            for k in sample.trials[j].steps.indices { sample.trials[j].steps[k].ms = k * 130 }
        }
        let stats = LabResults(trials: sample.trials)
        sample.test?.wpm = stats.wpm
        sample.test?.rawWPM = stats.rawWPM
        sample.test?.completedAt = Date().addingTimeInterval(Double(i - 4) * 3600)
        let file = m.reportsFolder.appending(path: "Zerkalo-2025-01-0\(i+1).json")
        var fixture = sample
        if i == 0 {
            fixture.test?.keyScore = nil
            for j in fixture.trials.indices { fixture.trials[j].offHandKeys = nil }
        }
        try! archiveEncoder.encode(fixture).write(to: file)
        let restored = SavedTest.read(file)!
        check(
            restored.test?.keyScore == stats.keyScore
                && LabResults(trials: restored.trials).keyScore == stats.keyScore,
            "legacy and new reports agree")
    }
    try! Data("{}".utf8).write(to: m.reportsFolder.appending(path: "Zerkalo-2024-ignore.json"))
    let training = m.reportsFolder.appending(path: "learning")
    try! FileManager.default.createDirectory(at: training, withIntermediateDirectories: true)
    func fixture(_ n: Int, _ words: String, _ physical: [String], hand: TypingHand = .right, learn: Bool = true)
    {
        var example = sample
        example.test?.passage = words
        example.test?.learn = learn
        example.trials = zip(words.split(separator: " "), physical).map { word, raw in
            var trial = sample.trials[0]
            trial.id = UUID(); trial.hand = hand; trial.target = String(word); trial.raw = raw
            return trial
        }
        try! archiveEncoder.encode(example).write(to: training.appending(path: "Zerkalo-2026-01-0\(n).json"))
    }
    func trained() -> [String: PracticeProfile] { PracticeLearning.profiles(in: training, after: nil) }
    fixture(1, "box box should", ["no,", "no,", "houlk"])
    fixture(2, "box should", ["no,", "houlk"], learn: false)
    check(trained().isEmpty, "same-session repetitions and disabled tests cannot activate learning")
    try! FileManager.default.copyItem(
        at: training.appending(path: "Zerkalo-2026-01-01.json"),
        to: training.appending(path: "Zerkalo-2026-01-01-copy.json"))
    check(trained().isEmpty, "copied reports cannot amplify a correction")
    fixture(3, "box should", ["no,", "houlk"])
    check(
        trained()["Right"]?.substitutions["x,"] != nil && trained()["Right"]?.omissions.isEmpty == true,
        "two runs learn a key")
    fixture(4, "should", ["houlk"])
    check(trained()["Right"]?.omissions["houlk"] == "should", "repeated missing initial")
    fixture(7, "our", ["ou"])
    check(trained()["Right"]?.missedRepeats == false, "one missed double is not a habit")
    fixture(8, "turned", ["yunik"])
    check(trained()["Right"]?.missedRepeats == true, "missed repeats transfer across words")
    fixture(5, "dog", ["dsg"], hand: .left)
    fixture(6, "dog", ["dsg"], hand: .left)
    check(
        trained()["Left"]?.substitutions["os"] != nil && trained()["Right"]?.substitutions["os"] == nil,
        "hands learn independently")
    check(
        PracticeLearning.profiles(in: training, after: Date()).isEmpty, "forget does not resurrect saved rules")
    let entries = SavedTest.summaries(in: m.reportsFolder)
    check(entries.count == 7, "completed reports only")
    let slip = RecurringSlip.mostFrequent(in: entries)
    check(
        slip?.pattern.word == "light" && slip?.pattern.expected == "h" && slip?.count == 4,
        "count slips by test")
    let archived = entries.first { $0.details.passage == m.exercise }!
    check(archived.comparison(in: entries)?.hasPrefix("+") == true, "previous run comparison")
    m.reset(); m.lesson("hello world"); m.start(); keys("hi")
    m.showArchive()
    // Return to AppKit so the asynchronous archive loader can publish.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
        render("archive")
        UserDefaults.standard.set(false, forKey: "accuracyTrend")
        render("archive-speed")
        UserDefaults.standard.removeObject(forKey: "accuracyTrend")
        m.showSaved(archived)
        check(
            !m.running && m.savedDetail?.stats.trials.count == 7 && m.composer.raw == "hi" && m.trials.isEmpty,
            "history leaves live session intact")
        render("saved")
        let light = m.savedDetail!.stats.trials[2]
        check(
            light.inputAnalysis.mistakes[3] == "h"
                && TraceView.delay(from: light.steps[0], to: light.steps[1]) >= 160, "replay step and timing")
        m.selected = light
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.4))
        render("replay", sheet: true)
        m.selected = nil
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.35))
        m.retrySaved(m.savedDetail!)
        check(
            m.pendingLesson?.previousWPM == archived.speed && m.composer.raw == "hi",
            "retry respects unfinished draft")
        m.pendingLesson = nil
        m.back()
        check(m.page == .archive && m.savedDetail == nil, "back to history")
        m.drill("h", including: "light")
        check(m.pendingLesson?.text.hasPrefix("light ") == true, "targeted drill starts with missed word")
        m.select(m.pendingLesson!)
        check(m.words.count == 8 && m.target == "light", "drill ready")
        print(
            "Passed archive isolation, recurring slips, replay, historical retry, 15 key drills and vocabulary checks"
        )
        print(
            "Passed adaptive history, collection filters, 200 sentences, draft protection, rotation and Next test"
        )
        w.close()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        check(NSApp.activationPolicy() == .accessory, "menu bar mode after closing")
        app.show()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
        check(w.isVisible && NSApp.activationPolicy() == .regular, "Dock restored on reopen")
        print(
            "Passed automatic completion for matched and missed final words, cancellation, chronological input trace, first guess after edits, guided hints, WPM chart, archive scope, privacy settings, retry, stable typing targets, draft protection, shortcuts, focused and paused input, lessons, session history, corrections, stats, JSON, rules, appearance, Dock and six screens"
        )
        Task { @MainActor in
            try! await stressHistory(sample, folder: m.reportsFolder)
            m.showArchive()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                render("year")
                exit(0)
            }
        }
    }
}

private func stressHistory(_ sample: Report, folder: URL) async throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let index = HistoryIndex()
    let clock = ContinuousClock()
    let count = 1097
    let initial = SavedTest.summaries(in: folder).count
    var archive = sample
    let start = Date()
    for i in 0..<count {
        archive.test?.completedAt = start.addingTimeInterval(-Double(i) * 36000)
        archive.test?.wpm = String(48 - i / 50)
        archive.test?.accuracy = String(99 - i / 81) + "%"
        let url = folder.appending(path: "Zerkalo-2025-stress-\(i).json")
        try encoder.encode(archive).write(to: url)
    }
    let symlink = folder.appending(path: "Zerkalo-2025-link.json")
    try FileManager.default.createSymbolicLink(
        at: symlink, withDestinationURL: folder.appending(path: "Zerkalo-2025-stress-0.json"))
    let begin = clock.now
    let cold = try await index.refresh(in: folder)
    let reads = await index.decoded
    let warmStart = clock.now
    let warm = try await index.refresh(in: folder)
    let warmed = clock.now
    let secondReads = await index.decoded
    precondition(cold.count == initial + count && cold.count == warm.count && reads == secondReads)
    let selection = HistorySelection(warm, query: "", period: .all, page: 999)
    precondition(selection.visible.count == 12 && selection.page.pages == 92 && selection.page.number == 91)
    precondition(selection.samples.count >= 15 && selection.samples.count <= 17)
    let period = selection.samples[3].period
    let month = HistorySelection(warm, query: "WATCH", period: period, page: 1)
    precondition(month.rows.count > 12 && month.rows.allSatisfy { $0.period == period })
    precondition(month.samples.allSatisfy { $0.item != nil })
    let years = (0..<42).map { i -> SavedTest in
        var info = sample.test!
        info.completedAt = Calendar.current.date(byAdding: .month, value: -i, to: start)!
        return SavedTest(url: folder.appending(path: "month-\(i)"), details: info)
    }
    let long = HistorySelection(years, query: "", period: .all, page: 0)
    precondition(long.scale == "Yearly averages" && long.samples.count <= 5)
    let year = HistorySelection(years, query: "", period: long.samples[1].period, page: 0)
    precondition(year.rows.count == 12 && year.samples.count == 12)
    let search = HistorySelection(warm, query: "hello", period: .all, page: 999)
    precondition(search.page.number == 0 && search.rows.count == 2)
    let changed = folder.appending(path: "Zerkalo-2025-stress-2.json")
    try Data("{}".utf8).write(to: changed, options: .atomic)
    try FileManager.default.removeItem(at: folder.appending(path: "Zerkalo-2025-stress-3.json"))
    let updated = try await index.refresh(in: folder)
    let updatedReads = await index.decoded
    precondition(updated.count == cold.count - 2 && updatedReads == reads + 1)
    print(
        "Verified \(warm.count) reports, \(selection.samples.count) months, \(selection.page.pages) pages. Cold \(begin.duration(to: warmStart)), warm \(warmStart.duration(to: warmed)), zero repeated decodes."
    )
}
