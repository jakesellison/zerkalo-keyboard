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
    precondition(model.page == .practice && !model.running)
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
        precondition(switches.count >= 3, "Missing shortcut switches")
        precondition(
            menus.allSatisfy { $0.width > 0 && $0.size == menus[0].size }, "Inconsistent menu sizes: \(menus)")
        precondition(
            (menus + switches).allSatisfy { abs($0.maxX - switches[0].maxX) < 1 },
            "Misaligned controls: \(menus+switches)")
    }
    let original = model.settings
    model.settings.appearance = .dark
    checkPreferences("zerkalo-settings.png")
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
        aligned(["dictionary-editor", "dictionary-save", "dictionary-forget", "switch-Learn corrections"])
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
    model.openSetup()
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
    precondition(app.window.attachedSheet != nil)
    print(
        "Verified Lab and keyboard navigation, aligned menus, dictionary, rules, history, search, themes and keyboard setup."
    )
    exit(0)
}
