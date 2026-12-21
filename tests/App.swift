import Cocoa
import SwiftUI

var practiceFrames = [String: CGRect]()
func runChecks(_ app: AppDelegate) {
    let model = app.lab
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
    precondition(Page.keyboardPages == [.typing, .words, .rules])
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
        let menus = ["Appearance", "Typing hand", "Corrections", "Next words", "Suggestion panel"].map {
            practiceFrames["menu-" + $0]!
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
        practiceFrames["switch-Smart Caps"] != nil && practiceFrames["switch-Learn from Practice"] != nil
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
    func clickReset(_ name: String, in target: NSWindow) {
        let frame = practiceFrames["reset-" + name]!
        let height = target === window ? target.frame.height : target.contentView!.bounds.height
        let point = NSPoint(x: frame.midX, y: height - frame.midY)
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: target.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        if name == "confirm", target.contentView?.hitTest(point) is NSButton {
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
        guard window.attachedSheet == nil else { print("Could not dismiss reset sheet"); exit(1) }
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
    let menusSize = practiceFrames["menu-Appearance"]!.size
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
        model.settings.rules = [
            AppRule(id: "test.notes", name: "Notes", correction: .careful, prediction: .phrases),
            AppRule(id: "test.chat", name: "Messages", correction: .bold, prediction: .smart),
            AppRule(id: "test.terminal", name: "Terminal", correction: .disabled, prediction: .off),
        ]
        capture(.rules, "rules" + suffix)
        aligned(["add-app", "menu-Notes next words", "menu-Messages next words", "menu-Terminal next words"])
        for rule in model.settings.rules {
            let first = practiceFrames["menu-" + rule.name + " corrections"]!
            let last = practiceFrames["menu-" + rule.name + " next words"]!
            precondition(first.size == menusSize && last.size == menusSize && first.midY == last.midY)
        }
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
