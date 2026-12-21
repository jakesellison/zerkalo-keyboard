import Cocoa
import SwiftUI

var practiceFrames = [String: CGRect]()
func runChecks(_ app: AppDelegate) {
    let model = app.lab
    verifySessionUpdates(model)
    verifyChoiceList()
    let phrases = "new word\nDeploy to Vercel!\n"
    precondition(DictionaryView.preview(phrases, at: phrases.startIndex) == "word")
    precondition(DictionaryView.preview(phrases, at: nil) == "Vercel")
    precondition(DictionaryView.preview(phrases, at: phrases.endIndex) == nil)
    precondition(DictionaryView.preview("☀️", at: nil) == nil)
    let legacy = try! JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(Settings()))
    precondition(legacy.hand == nil && legacy.typingHand == .right)
    precondition(legacy.practiceCounts == nil && legacy.smartCaps == nil)
    var smart = legacy
    smart.smartCaps = true
    let savedSmart = try! JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(smart))
    precondition(savedSmart.forApp(nil).smartCaps == true)
    var changed = legacy
    changed.hand = .left
    let loaded = try! JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(changed))
    precondition(loaded.forApp(nil).typingHand == .left)
    precondition(app.window.title == "Zerkalo")
    for key in ["CFBundleName", "CFBundleDisplayName"] {
        precondition(Bundle.main.object(forInfoDictionaryKey: key) as? String == "Zerkalo")
    }
    precondition(model.page == .typing && !model.running)
    precondition(Page.labPages.map(\.rawValue) == ["Practice", "Results", "History"])
    precondition(Page.keyboardPages == [.typing, .words, .rules, .sessions])
    precondition(!model.saveTests && model.trials.isEmpty)
    precondition(Search(m: model).matches == Page.allCases)
    let view = app.window.contentView!
    func capture(_ page: Page, _ filename: String) {
        model.page = page
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
        view.layoutSubtreeIfNeeded()
        let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: image)
        try! image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "build/" + filename))
    }
    func checkPreferences(_ filename: String) {
        capture(.typing, filename)
        let menus = [
            "Appearance", "Typing hand", "Corrections", "Next words", "Suggestion panel", "Caps", "Punctuation",
            "Typos",
        ].map {
            practiceFrames["menu-" + $0]!
        }
        for name in ["Corrections", "Punctuation", "Suggestion panel", "Typing hand"] {
            let demo = practiceFrames["example-" + name]!
            let control = practiceFrames["menu-" + name]!
            precondition(demo.maxX < control.minX && abs(demo.midY - control.midY) < 1)
        }
        let switches = practiceFrames.filter { $0.key.hasPrefix("switch-") }.map { $0.value }
        precondition(switches.count >= 6, "Missing shortcut switches")
        precondition(
            menus.allSatisfy { $0.width > 0 && $0.size == menus[0].size }, "Inconsistent menu sizes: \(menus)")
        precondition(
            (menus + switches).allSatisfy { abs($0.maxX - switches[0].maxX) < 1 },
            "Misaligned controls: \(menus+switches)")
    }
    let original = model.settings
    model.settings.appearance = .dark
    model.settings.useLearnedCorrections = false
    model.keyboard = .missing
    checkPreferences("zerkalo-settings.png")
    precondition(practiceFrames["setup-header"] != nil, "Setup remains available after skipping Welcome")
    precondition(
        practiceFrames["menu-Caps"] != nil && practiceFrames["switch-Learn from Practice"] != nil
            && practiceFrames["switch-Learned assistance"] != nil)
    let zerkalo = KeyboardChoice(id: KeyboardSetup.identifier, name: "Zerkalo")
    let other = KeyboardChoice(id: "test.other", name: "Other keyboard")
    for state in KeyboardSetup.allCases {
        precondition(zerkalo.offered(when: state) == (state == .enabled))
        precondition(other.offered(when: state) == (state == .active))
    }
    precondition(!other.select(), "A missing source must not change the keyboard")
    model.keyboardChoices = [zerkalo, other]
    model.keyboard = .active
    capture(.typing, "zerkalo-active.png")
    precondition(practiceFrames["keyboard-status"]!.width > 80)
    model.keyboard = .enabled
    capture(.practice, "zerkalo-inactive.png")
    model.keyboard = .missing
    model.keyboardChoices = []
    var demo = Settings()
    var patterns = PracticeProfile()
    patterns.substitutions = ["x,": 0.45, "v,": 0.16]
    patterns.omissions = ["houlk": "should"]
    patterns.missedRepeats = true
    demo.practiceProfiles = ["Right": patterns]
    demo.useLearnedCorrections = false
    let samples = ProfilePattern.patterns(settings: demo, hand: .right)
    print("Example types", samples.map { $0.label })
    precondition(samples.count == 4 && samples.filter(\.changesSpace).count == 2)
    precondition(ProfilePattern.patterns(settings: demo, hand: .left).isEmpty)
    precondition(
        samples.contains {
            $0.examples.count == 1 && $0.examples.first?.word == "should" && !$0.changesSpace
                && $0.examples.first?.missing == "l"
        })
    precondition(samples[0].label == "Comma for X" && samples[1].label == "Comma for V")
    for (i, letter) in ["x", "v"].enumerated() {
        let probes = samples[i].examples
        precondition(Set(probes.map(\.word)).count == 3)
        for sample in probes {
            precondition(
                sample.changesSpace && sample.after.first == sample.word && sample.before.first != sample.word)
            precondition(
                String(Array(sample.word)[sample.highlight!]) == letter
                    && Array(sample.raw)[sample.highlight!] == ",")
        }
    }
    precondition(
        samples.last?.examples.count == 3
            && samples.last?.examples.allSatisfy { !$0.changesSpace && $0.missing != nil } == true)
    precondition(demo.activeProfile == nil)
    let id = Engine.shared.decoder!.invokeMethod("voteID", withArguments: ["", "mokil", "modes"])!.toString()!
    var choices = PracticeCounts()
    choices.readingVotes = [id: 3]
    var personal = Settings()
    personal.practiceCounts = ["Right": choices, "Left": choices]
    for hand in TypingHand.allCases {
        let votes = ProfilePattern.patterns(settings: personal, hand: hand)
        precondition(
            votes.first?.examples.first?.after.first == "modes"
                && votes.first?.examples.first?.before.first == "model")
    }
    model.settings = demo
    model.previewProfile()
    for _ in 0..<100 where practiceFrames["profile-effect-0"] == nil {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    }
    precondition(practiceFrames["profile-effect-0"] != nil, "Preview did not finish loading")
    let sheetView = app.window.attachedSheet!.contentView!
    sheetView.layoutSubtreeIfNeeded()
    let snapshot = sheetView.bitmapImageRepForCachingDisplay(in: sheetView.bounds)!
    sheetView.cacheDisplay(in: sheetView.bounds, to: snapshot)
    try! snapshot.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "build/profile-preview.png"))
    let previewWindow = app.window.attachedSheet!
    // Different examples can have identical geometry. Verify the rendered
    // key and word area changes, excluding the tab bar and pointer hover.
    let region = sheetView.bounds.insetBy(dx: 20, dy: 110)
    func comparisonPixels() -> Data {
        let bitmap = sheetView.bitmapImageRepForCachingDisplay(in: region)!
        sheetView.cacheDisplay(in: region, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])!
    }
    var rendered = Set([comparisonPixels()])
    for i in samples.indices.dropFirst() {
        let frame = practiceFrames["profile-tab-\(i)"]!
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let click = NSEvent.mouseEvent(
                with: type, location: NSPoint(x: frame.midX, y: sheetView.bounds.height - frame.midY),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: previewWindow.windowNumber, context: nil, eventNumber: 1, clickCount: 1,
                pressure: 1)!
            previewWindow.sendEvent(click)
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.16))
        sheetView.cacheDisplay(in: sheetView.bounds, to: snapshot)
        try! snapshot.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "build/profile-example-\(i).png"))
        precondition(rendered.insert(comparisonPixels()).inserted, "Example \(i) did not change the comparison")
    }
    precondition(model.settings == demo)
    model.previewingProfile = false
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.45))
    // Exercise the real sheet with an isolated test model. No on-disk writes.
    let resetModel = LabModel(test: true)
    resetModel.settings = demo
    resetModel.settings.practiceCounts = personal.practiceCounts
    resetModel.vocabulary = "TestEntry"
    let populated = resetModel.settings
    let host = NSHostingController(
        rootView: LearningSettings(m: resetModel).padding(22).frame(width: 630).background(canvas))
    let window = NSWindow(contentViewController: host)
    model.page = .words
    window.makeKeyAndOrderFront(nil)
    settle()
    func clickReset(_ name: String, in target: NSWindow) { clickTarget("reset-" + name, in: target) }
    func clickTarget(_ name: String, in target: NSWindow) {
        let frame = practiceFrames[name]!
        let height = target === window ? target.frame.height : target.contentView!.bounds.height
        let point = NSPoint(x: frame.midX, y: height - frame.midY)
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: target.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        if name == "reset-confirm", target.contentView?.hitTest(point) is NSButton {
            NSApp.postEvent(event(.leftMouseUp), atStart: true)
            target.sendEvent(event(.leftMouseDown))
        } else {
            target.sendEvent(event(.leftMouseDown))
            target.sendEvent(event(.leftMouseUp))
        }
        settle()
    }
    for cancel in [true, false] {
        clickReset("open", in: window)
        guard let sheet = window.attachedSheet, let field = sheet.firstResponder as? NSTextView,
            field.string.isEmpty
        else { print("Reset sheet did not open with a fresh field"); exit(1) }
        field.insertText("RESE", replacementRange: field.selectedRange())
        settle()
        clickReset("confirm", in: sheet)
        precondition(window.attachedSheet != nil && resetModel.settings == populated)
        field.insertText("T", replacementRange: field.selectedRange())
        settle()
        if cancel {
            let content = sheet.contentView!
            let image = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
            content.cacheDisplay(in: content.bounds, to: image)
            try! image.representation(using: .png, properties: [:])!.write(
                to: URL(fileURLWithPath: "build/reset-learning.png"))
        }
        clickReset(cancel ? "cancel" : "confirm", in: sheet)
        let end = Date(timeIntervalSinceNow: 1)
        while window.attachedSheet != nil && Date() < end {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        guard window.attachedSheet == nil else {
            print("Could not dismiss reset sheet", cancel ? "cancel" : "confirm")
            exit(1)
        }
        if cancel { precondition(resetModel.settings == populated) }
    }
    var expected = populated
    expected.practiceCounts = nil
    expected.practiceProfiles = nil
    expected.forgetPracticeBefore = resetModel.settings.forgetPracticeBefore
    precondition(expected.forgetPracticeBefore != nil && resetModel.settings == expected)
    precondition(resetModel.vocabulary == "TestEntry")
    window.orderOut(nil)
    app.window.makeKeyAndOrderFront(nil)
    print("Verified partial confirmation, cancel, fresh field and confirmed reset of synthetic learning.")
    model.settings = original
    let preview = NSHostingView(
        rootView: SettingChoices(selection: Binding.constant(Panels.adaptive)) {}.background(canvas))
    preview.appearance = NSAppearance(named: .darkAqua)
    preview.setFrameSize(preview.fittingSize)
    preview.layoutSubtreeIfNeeded()
    precondition(preview.bounds.height > 130 && preview.bounds.width == 328)
    let rep = preview.bitmapImageRepForCachingDisplay(in: preview.bounds)!
    preview.cacheDisplay(in: preview.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "build/panel-explainer.png"))
    model.settings.appearance = .light
    model.settings.hand = .left
    model.settings.prediction = .off
    model.settings.correction = .disabled
    model.settings.panels = .manual
    checkPreferences("zerkalo-settings-light.png")
    let rightEdge = practiceFrames["menu-Appearance"]!.maxX
    func aligned(_ names: [String]) {
        for name in names {
            guard let frame = practiceFrames[name] else { preconditionFailure("Missing " + name) }
            precondition(abs(frame.maxX - rightEdge) < 1, "Misaligned \(name) at \(frame)")
        }
    }
    model.settings = original
    for theme in [Theme.dark, .light] {
        model.settings.appearance = theme
        let suffix = theme == .dark ? ".png" : "-light.png"
        model.vocabulary = ""
        capture(.words, "dictionary-empty" + suffix)
        model.vocabulary = "Zerkalo\nRed Ducks\nCan we meet on Friday?"
        capture(.words, "dictionary" + suffix)
        aligned([
            "dictionary-editor", "dictionary-save",
        ])
        precondition(model.dirty)
        model.vocabulary = ""
        model.settings.rules = []
        capture(.rules, "rules-empty" + suffix)
        capture(.sessions, "sessions-empty" + suffix)
        model.settings.addRule(id: "com.apple.Notes", name: "Notes")
        model.settings.addRule(id: "com.apple.MobileSMS", name: "Messages")
        model.settings.addRule(id: "com.apple.Terminal", name: "Terminal")
        model.settings.rules[0].overrides?.capsLevel = .strong
        model.settings.rules[1].setLearning(true)
        model.settings.rules[2].overrides?.correction = .disabled
        precondition(model.settings.rules[2].correction == .disabled)
        func checkRows() {
            for rule in model.settings.rules {
                let first = practiceFrames["edit-" + rule.id]!
                let toggle = practiceFrames["learn-" + rule.id]!
                let last = practiceFrames["history-" + rule.id]!
                precondition(abs(first.midY - toggle.midY) < 1 && abs(last.midY - toggle.midY) < 1)
                precondition(first.maxX <= toggle.minX && toggle.maxX <= last.minX)
            }
        }
        capture(.rules, "rules" + suffix)
        aligned(["add-app"] + model.settings.rules.map { "history-" + $0.id })
        checkRows()
        let size = view.bounds.size
        app.window.setContentSize(NSSize(width: 940, height: 654))
        capture(.rules, "rules-small" + suffix)
        checkRows()
        clickTarget("edit-com.apple.Notes", in: app.window)
        guard let editor = app.window.attachedSheet, let contents = editor.contentView else {
            fatalError("Missing rule editor")
        }
        let snapshot = contents.bitmapImageRepForCachingDisplay(in: contents.bounds)!
        contents.cacheDisplay(in: contents.bounds, to: snapshot)
        try! snapshot.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "build/rule-editor" + suffix))
        precondition(practiceFrames["override-Caps"]!.maxX == practiceFrames["override-Next words"]!.maxX)
        clickTarget("restore-Caps", in: editor)
        precondition(model.settings.rules[0].overrides?.capsLevel == nil)
        model.settings.rules[0].overrides?.capsLevel = .strong
        settle()
        clickTarget("rule-defaults", in: editor)
        precondition(model.settings.rules[0].overrides == TypingOverrides())
        clickTarget("rule-done", in: editor)
        precondition(app.window.attachedSheet == nil)
        app.window.setContentSize(size)
        settle()
        clickTarget("history-com.apple.MobileSMS", in: app.window)
        precondition(model.page == .sessions && model.sessionApp == "com.apple.MobileSMS")
        capture(.sessions, "sessions" + suffix)
        model.back()
        precondition(model.page == .rules)
        capture(.archive, "history-empty" + suffix)
        aligned(["switch-Save completed tests"])
        capture(.results, "results-empty" + suffix)
        model.newPassage(.adaptive, length: 2)
        capture(.practice, "practice" + suffix)
    }
    model.settings = original
    for page in Page.allCases {
        model.page = page
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        precondition(model.page == page)
    }
    func settle() {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.42))
    }
    func welcomeShot(_ name: String) {
        settle()
        let sheet = app.window.attachedSheet!.contentView!
        let image = sheet.bitmapImageRepForCachingDisplay(in: sheet.bounds)!
        sheet.cacheDisplay(in: sheet.bounds, to: image)
        try! image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "build/welcome-" + name + ".png"))
    }
    func typeInSheet(_ keys: String) {
        let sheet = app.window.attachedSheet!
        for key in keys {
            let codes: [Character: UInt16] = [
                "h": 4, "i": 34, "l": 37, "o": 31, "g": 5, "e": 14, "s": 1, "w": 13, " ": 49, "x": 7,
            ]
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
                context: nil, characters: String(key), charactersIgnoringModifiers: String(key),
                isARepeat: false, keyCode: codes[key]!)!
            sheet.sendEvent(event)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.03))
        }
    }
    let defaults = UserDefaults(suiteName: "ZerkaloTests." + UUID().uuidString)!
    defaults.set(true, forKey: "sawKeyboardSetup")
    model.showWelcomeIfNeeded(defaults: defaults)
    precondition(!model.showingSetup)
    defaults.removeObject(forKey: "sawKeyboardSetup")
    model.keyboard = .active
    model.showWelcomeIfNeeded(defaults: defaults)
    precondition(!model.showingSetup)
    model.keyboard = .missing
    model.settings.appearance = .dark
    model.showWelcomeIfNeeded(defaults: defaults)
    welcomeShot("right")
    typeInSheet("hx")
    precondition(model.welcome?.position == 1 && model.welcome?.missed == true, "Welcome must focus on opening")
    model.welcome?.press("delete")
    precondition(model.welcome?.position == 0)
    let first = practiceFrames["welcome-key-0"]!
    let sheet = app.window.attachedSheet!
    let point = NSPoint(x: first.midX, y: sheet.contentView!.bounds.height - first.midY)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let click = NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        sheet.sendEvent(click)
    }
    settle()
    precondition(model.welcome?.position == 1, "Clickable key should advance once")
    typeInSheet("illo ")
    precondition(model.welcome?.complete == true)
    welcomeShot("complete")
    model.finishWelcome(setup: false)
    settle()
    precondition(model.page == .practice && !model.running && model.trials.isEmpty && model.steps.isEmpty)
    model.settings.appearance = .light
    model.openWelcome()
    settle()
    model.welcome = WelcomeLesson(hand: .left)
    welcomeShot("left")
    typeInSheet("gessw ")
    precondition(model.welcome?.complete == true)
    model.finishWelcome(setup: true)
    settle()
    precondition(model.settings.typingHand == .left && model.welcome == nil && app.window.attachedSheet != nil)
    model.showingSetup = false
    settle()
    model.openWelcome()
    settle()
    model.finishWelcome(setup: false)
    settle()
    precondition(model.welcome == nil && !model.showingSetup && model.trials.isEmpty)
    print("Verified welcome, both hands, first focus, corrections, skip, replay and setup handoff.")
    model.openSetup()
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
    precondition(app.window.attachedSheet != nil)
    print(
        "Verified Lab and keyboard navigation, aligned menus, dictionary, rules, history, search, themes and keyboard setup."
    )
    exit(0)
}

private func verifySessionUpdates(_ model: LabModel) {
    let scratch = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: scratch) }
    let store = ChoiceStore(settingsURL: scratch.appending(path: "settings.json"))
    var rule = AppRule(id: "com.apple.finder", name: "Finder", correction: .balanced, prediction: .phrases)
    precondition(AppIcon.resolve(rule.id) != nil)
    rule.setLearning(true)
    var settings = Settings()
    settings.rules = [rule]
    try! settings.save(to: store.settingsURL)
    let sheet = NSHostingView(
        rootView: ChoiceReport(store: store, rule: .constant(rule), model: model)
            .frame(width: 540, height: 490))
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 540, height: 490), styleMask: [.borderless], backing: .buffered,
        defer: false)
    window.contentView = sheet
    window.orderBack(nil)
    defer { window.orderOut(nil) }
    func waitFor(_ n: Int) {
        let deadline = Date(timeIntervalSinceNow: 0.85)
        let name = "session-accepted-" + String(n)
        while Date() < deadline && practiceFrames[name] == nil {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        precondition(practiceFrames[name] != nil, "No live update for " + name)
    }
    waitFor(0)
    let start = Date()
    for n in 1...5 {
        try! store.change(rule.feedbackID!) { data, _ in
            data.update(rule) { session in
                var row = ChoiceTrace(
                    hand: .right, elapsedMS: [480, 1020, 1980, 1550, 700][n - 1], finished: true)
                if n == 3 {
                    row.group = ["works", "words"]
                    row.steps.append(.init(action: .cycle, ms: 1200, rank: 2))
                    row.cycles = 1
                }
                row.steps.append(.init(action: .space, ms: row.elapsedMS, rank: n == 3 ? 2 : 1))
                session.record(row, replacing: nil)
            }
        }
        waitFor(n)
    }
    print("Five visible updates after atomic writes in", Date().timeIntervalSince(start), "seconds")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.25))
    let image = sheet.bitmapImageRepForCachingDisplay(in: sheet.bounds)!
    sheet.cacheDisplay(in: sheet.bounds, to: image)
    try! image.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "build/live-session.png"))
}

private func verifyChoiceList() {
    func id(_ word: String, after previous: String? = nil, hand: String = "Right") -> String {
        let prior = previous.map { SessionChoice.words.firstIndex(of: $0)! + 1 } ?? 0
        let chosen = SessionChoice.words.firstIndex(of: word)! + 1
        return "\(hand).v1.\(prior).\(chosen)"
    }
    let votes = [
        id("yep"): 1, id("wire", after: "actually"): 1, id("make", after: "i"): 1,
        id("words", after: "committing"): 1, id("world", after: "the", hand: "Left"): 3,
    ]
    let rows = SessionChoice.rows(votes)
    precondition(rows.map(\.word) == ["world", "make", "wire", "words", "yep"])
    precondition(rows.last?.previous == nil && rows[1].previous == "I" && rows[3].previous == "committing")
    precondition(rows[0].keys == Composer.keys(for: "world", hand: .left))
    precondition(rows[3].keys == Composer.keys(for: "words", hand: .right))
    let works = SessionChoice.words.firstIndex(of: "works")!
    precondition(rows[3].alternatives.contains(works))
    precondition(rows[3].replacingWord(with: works) == id("works", after: "committing"))
    precondition(SessionChoice.rows(["Right.v1.0.0": 1, "Right.v1.0.10200": 1]).isEmpty)
    for active in [true, false] {
        let width: CGFloat = active ? 680 : 540
        let list = NSHostingView(
            rootView: ScrollView {
                SessionChoiceList(rows: active ? rows.filter { $0.hand == .right } : rows, active: active) {
                    _, _ in
                }
            }.frame(width: width, height: 306).padding(18).background(canvas))
        list.appearance = NSAppearance(named: active ? .darkAqua : .aqua)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width + 36, height: 342),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = list
        window.orderBack(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        list.layoutSubtreeIfNeeded()
        let rep = list.bitmapImageRepForCachingDisplay(in: list.bounds)!
        list.cacheDisplay(in: list.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: active ? "build/choices-active.png" : "build/choices-stopped.png"))
        window.orderOut(nil)
    }
    print("Verified word choices, context, alternatives, editing IDs and both session layouts.")
}
