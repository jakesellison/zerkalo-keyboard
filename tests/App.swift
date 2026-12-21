import Cocoa
import SwiftUI

var practiceFrames = [String: CGRect]()
func runChecks(_ app: AppDelegate) {
    let model = app.lab
    let legacy = try! JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(Settings()))
    precondition(legacy.hand == nil && legacy.typingHand == .right)
    precondition(legacy.practiceCounts == nil)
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
    checkPreferences("zerkalo-settings.png")
    precondition(
        practiceFrames["switch-Learn from Practice"] != nil
            && practiceFrames["switch-Learned assistance"] != nil)
    var demo = Settings()
    var patterns = PracticeProfile()
    patterns.substitutions = ["x,": 0.45, "v,": 0.16]
    patterns.omissions = ["houlk": "should"]
    patterns.missedRepeats = true
    demo.practiceProfiles = ["Right": patterns]
    demo.useLearnedCorrections = false
    let samples = ProfileExample.examples(settings: demo, hand: .right)
    print("Example types", samples.map { $0.word })
    precondition(samples.count == 4 && samples.filter(\.changesSpace).count == 2)
    precondition(ProfileExample.examples(settings: demo, hand: .left).isEmpty)
    precondition(samples.contains { $0.word == "should" && !$0.changesSpace && $0.missing == "l" })
    precondition(demo.activeProfile == nil)
    let id = Engine.shared.decoder!.invokeMethod("voteID", withArguments: ["", "mokil", "modes"])!.toString()!
    var choices = PracticeCounts()
    choices.readingVotes = [id: 3]
    var personal = Settings()
    personal.practiceCounts = ["Right": choices, "Left": choices]
    for hand in TypingHand.allCases {
        let votes = ProfileExample.examples(settings: personal, hand: hand)
        precondition(votes.first?.after.first == "modes" && votes.first?.before.first == "model")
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
