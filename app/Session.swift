import Cocoa
import SwiftUI
import UniformTypeIdentifiers
import Carbon

enum Page: String, CaseIterable {
    case typing = "Typing", words = "Dictionary", rules = "App rules", sessions = "Learning sessions"
    case practice = "Practice", results = "Results", archive = "History"
    case exercises = "Exercises"
    static let labPages: [Page] = [.practice, .results, .archive]
    static let keyboardPages: [Page] = [.typing, .words, .rules, .sessions]
    var symbol: String {
        switch self {
        case .practice: return "keyboard"
        case .exercises: return "list.bullet"
        case .results: return "chart.bar"
        case .typing: return "slider.horizontal.3"
        case .words: return "book.closed"
        case .rules: return "square.grid.2x2"
        case .sessions: return "waveform.path.ecg"
        case .archive: return "clock.arrow.circlepath"
        }
    }
}

final class LabModel: ObservableObject {
    private(set) var past = [Page]()
    private(set) var future = [Page]()
    private var navigating = false
    @Published var page = Page.typing {
        didSet {
            guard page != oldValue else { return }
            if !navigating {
                past.append(oldValue)
                if past.count > 50 { past.removeFirst() }
                future = []
            }
            if page != .practice { pause() }
            if oldValue == .archive { savedDetail = nil }
        }
    }
    func back() {
        if savedDetail != nil { savedDetail = nil; return }
        guard let previous = past.popLast() else { return }
        future.append(page); navigating = true; page = previous; navigating = false
    }
    func forward() {
        guard let next = future.popLast() else { return }
        past.append(page); navigating = true; page = next; navigating = false
    }
    @Published var sessionApp: String?
    func showSessions(for id: String) {
        sessionApp = id
        page = .sessions
    }
    private let testing: Bool
    @Published var keyboard = KeyboardSetup.missing
    @Published var keyboardChoices = [KeyboardChoice]()
    @Published var showingSetup = false
    @Published var welcome: WelcomeLesson?
    @Published var settings = Settings() {
        didSet {
            if settings.rules != oldValue.rules || settings.correction != oldValue.correction
                || settings.prediction != oldValue.prediction
            {
                var resolved = settings
                resolved.syncRules()
                if resolved.rules != settings.rules { settings.rules = resolved.rules }
            }
            if settings.typingHand != oldValue.typingHand { preparePassage() }
            if started && !done && (!settings.learn || settings.typingHand != oldValue.typingHand) {
                if !exercise.isEmpty { canTrainTest = false }
                if !steps.isEmpty { skipWord = true }
            }
        }
    }
    @Published private(set) var settingsUnavailable = false
    @Published var issue: String?
    @Published var vocabulary = ""
    private var savedWords = ""
    var dirty: Bool { vocabulary != savedWords }
    @Published var searching = false
    func openSearch() { pause(); searching = true }
    @Published var recording: FreeRecording?
    @Published var lastRecording: URL?
    @Published var running = false
    @Published var composer = Composer()
    @Published var entry = WordEntry()
    var canAddWord: Bool {
        running && pad == nil && composer.canAddWord && composer.liveChoices != nil
            && composer.presentation != .hidden
    }
    func entryEvent(_ event: NSEvent) -> Bool {
        guard entry.active || (event.type == .keyDown && event.keyCode == 48 && canAddWord) else {
            return false
        }
        guard let action = entry.handle(event, hand: settings.typingHand, canFocus: canAddWord) else {
            return false
        }
        let priorPosition = position
        applyEntry(action)
        recording?.choice(self, key: "Dictionary", source: "panel", before: priorPosition)
        return action != .pass
    }
    private func applyEntry(_ action: WordEntry.Action) {
        forecast.clear(); prediction = ""
        switch action {
        case .cancel, .pass:
            entry = WordEntry()
            scheduleFinish()
        case .redraw:
            cancelFinish()
            entry.offerContext(composer.prefix)
        case .save:
            guard !dirty else { entry.error = "Save your Dictionary edits first."; return }
            do {
                #if LAB_TEST
                    let text = try PersonalWords.add(
                        entry.word, context: entry.savedContext, to: testDictionary)
                #else
                    let text = try PersonalWords.add(
                        entry.word, context: entry.savedContext, to: composer.engine.vocabulary)
                #endif
                savedWords = text; vocabulary = text
                composer.engine.applyVocabulary(text)
                composer.choosePersonalWord(entry.word, preservingPracticeInput: true)
                entry = WordEntry()
                skipWord = true
                commit("Add word")
            } catch {
                entry.error =
                    (error as? PersonalWords.Failure)?.errorDescription ?? "Couldn’t save. Check Dictionary."
            }
        }
    }
    #if LAB_TEST
        let testDictionary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    #endif
    @Published var trials = [Trial]()
    @Published var steps = [Stroke]()
    static let passage =
        "on the way home we took the long road along the river and stopped to watch the last of the light move across the water"
    @Published private(set) var exercise = LabModel.passage {
        didSet { preparePassage() }
    }
    private(set) var words = [String]()
    private var hints = [String]()
    private func preparePassage() {
        words = exercise.split(separator: " ").map(String.init)
        hints = words.map { Composer.keys(for: $0, hand: settings.typingHand) }
    }
    @Published var pendingLesson: PracticeSet?
    private(set) var deck = PracticeDeck()
    private(set) var collection: CollectionMode?
    @Published private(set) var started = false
    @Published var position = 0
    @Published var selected: Trial?
    @Published var savedDetail: SavedDetail?
    var replayDrill: PracticeSet?
    private(set) var previousWPM: Int?
    // Returning to history should not disturb a paused passage.
    func showSaved(_ item: SavedTest) {
        guard let report = SavedTest.read(item.url), let test = report.test else {
            issue = "This test could not be opened. Check the file in the Tests folder."
            return
        }
        savedDetail = SavedDetail(item: item, stats: LabResults(trials: report.trials), test: test)
    }
    func showArchive() {
        savedDetail = nil
        page = .archive
    }
    func drill(_ key: Character, including word: String? = nil) {
        request(deck.drill(PracticeDeck.physical(key, hand: settings.typingHand), including: word))
    }
    @Published private(set) var pad: SymbolPad?
    // Keep punctuation attached to the word. A snapshot at each mark lets
    // Backspace restore the original word and its choices, even after Space.
    private struct Part {
        let input: Composer
        let mark: String
        var text: String { input.final + mark }
        var keys: String { input.originalKeys + mark }
    }
    private var parts = [Part]()
    private var fixedText: String { parts.map(\.text).joined() }
    private var fixedKeys: String { parts.map(\.keys).joined() }
    var hasDraft: Bool { !parts.isEmpty || !composer.raw.isEmpty }
    var draftKeys: String { fixedKeys + composer.raw }
    private func insertMark(_ value: String, key: String) {
        guard steps.count < 256, trials.count < 500 else {
            hint = "Finish this word or clear the session"; return
        }
        if clock == nil { clock = ProcessInfo.processInfo.systemUptime }
        forecast.clear(); prediction = ""; reviewUntil = 0; hint = ""
        highlight(key)
        let previous = composer
        parts.append(Part(input: previous, mark: value))
        composer = previous.afterMark(value)
        if var current = pad {
            pad = current.keepOpen(after: value) ? current : nil
        }
        steps.append(trace(key, composer))
    }

    private func symbolKey(_ key: String, capital: Bool) -> Bool {
        if key == "⌥" {
            forecast.clear(); prediction = ""; reviewUntil = 0; hint = ""
            flash = ""
            pad = pad == nil ? SymbolPad(hand: settings.typingHand) : nil
            return true
        }
        if let current = pad {
            switch key {
            case "⇧": pad?.advance(); return true
            case "Esc": pad = nil; return true
            case "Space", "Return": pad = nil
            case "⌫": return false
            default:
                if let output = current.output(key) { insertMark(output, key: key); return true }
                pad = nil
            }
        }
        // Ordinary digits and unambiguous punctuation also work directly.
        if !capital, key.count == 1, let ch = key.first, ch.isASCII || "–—…‘’“”".contains(ch),
            (ch.isNumber || ch.isPunctuation || ch.isSymbol),
            !settings.typingHand.handles(ch)
        {
            insertMark(key, key: key); return true
        }
        return false
    }
    @Published var flash = ""
    @Published var prediction = ""
    @Published private var sessionFile: URL?
    @Published private var testFile: URL?
    var exported: URL? { showingTest ? testFile : sessionFile }
    @Published var saveTests = false
    private var completedAt: Date?
    let reportsFolder: URL
    let historyIndex = HistoryIndex()
    private var automaticReport: URL?
    @Published var hint = ""
    @Published var focusRequest = 0
    @Published var expanded = false
    private var inputs = [PracticeInput]()
    private var offHandKeys = [Int: Int]()
    private var inputClock: TimeInterval?
    private var inputElapsed = 0.0
    private var originalGuess: String?
    private var finishTimer: Timer?
    var lastDraft: Bool { position == words.count - 1 && !composer.raw.isEmpty }
    var matchedKeys: Int {
        zip(keyHint.lowercased(), composer.raw.lowercased()).prefix(while: { $0 == $1 }).count
    }
    var keyCorrection: String? {
        guard let target, !onTrack, composer.final.lowercased() != target.lowercased() else { return nil }
        let offset = matchedKeys
        guard let letter = target.dropFirst(offset).first, let key = keyHint.dropFirst(offset).first else {
            return "Extra key · ⌫"
        }
        return letter.lowercased() == key.lowercased()
            ? "Use \(key.uppercased())" : "\(letter.uppercased()) is on \(key.uppercased())"
    }
    var currentTrials: ArraySlice<Trial> { trials.suffix(position) }
    var showingPrefix: Bool {
        // Backspace can leave the decoder showing literal keys. Guided
        // still knows the intended prefix until a choice is made.
        onTrack && composer.choice == nil && composer.raw.count < keyHint.count
    }
    var visibleDraft: String {
        showingPrefix
            ? composer.formatted(String((target ?? "").prefix(composer.raw.count))) : fixedText + composer.shown
    }
    var currentText: String {
        (currentTrials.map(\.chosen) + (hasDraft ? [visibleDraft] : [])).joined(separator: " ")
    }
    func focusPractice() {
        guard page == .practice, !searching, selected == nil, pendingLesson == nil else { return }
        if !running { start() }
        focusRequest += 1
    }
    func editLastWord() {
        guard done, !history.isEmpty, page == .practice || showingTest else { return }
        page = .practice
        testScope = false
        running = true
        testFile = nil
        record("Edit", source: "button")
        reopen("Edit")
        focusRequest += 1
    }
    func tapKey(_ key: String) {
        if done && key == "⌫" { editLastWord(); return }
        guard !done else { return }
        if !running { focusPractice() }
        press(key, source: "screen")
    }
    private var flashID = 0
    private func highlight(_ key: String) {
        flash = key; flashID += 1
        let id = flashID
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            if self?.flashID == id { self?.flash = "" }
        }
    }
    let forecast = Forecast()
    var target: String? { words.indices.contains(position) ? words[position] : nil }
    var done: Bool { !exercise.isEmpty && target == nil }
    var keyHint: String { hints.indices.contains(position) ? hints[position] : "" }
    var onTrack: Bool { target != nil && keyHint.lowercased().hasPrefix(composer.raw.lowercased()) }
    var alternativeTarget: Int? {
        guard let target, composer.final.lowercased() != target.lowercased(),
            !onTrack || composer.raw.count == keyHint.count
        else { return nil }
        return composer.readings.dropFirst(2).firstIndex { $0.lowercased() == target.lowercased() }
    }
    var nextKey: String {
        guard target != nil else { return "" }
        if composer.final.lowercased() == target?.lowercased() { return "Space" }
        guard onTrack else { return keyHint.dropFirst(matchedKeys).first.map { String($0).lowercased() } ?? "" }
        guard let letter = keyHint.dropFirst(composer.raw.count).first else { return "" }
        return String(letter).lowercased()
    }
    @Published var testScope = false
    var showingTest: Bool { page == .results && done && testScope }
    var results: LabResults { LabResults(trials: showingTest ? Array(currentTrials) : trials) }
    var misses: [String] { LabResults(trials: trials).misses }
    private func canBeginTest() -> Bool {
        guard trials.count < 500 else {
            issue =
                "Open Results and choose New session to keep practicing. Export first to keep your current attempts."
            return false
        }
        return true
    }
    func retrySaved(_ item: SavedDetail) {
        request(PracticeSet(text: item.test.passage, previousWPM: item.item.speed))
    }
    func retryTest() {
        guard showingTest, canBeginTest() else { return }
        let baseline = Int(results.wpm)
        lesson(exercise)
        previousWPM = baseline
        focusPractice()
    }
    private var clock: TimeInterval?
    private var elapsed = 0.0
    private var duration: Double {
        elapsed + (clock.map { max(0, ProcessInfo.processInfo.systemUptime - $0) } ?? 0)
    }
    private var history = [(input: Composer, parts: [Part])]()
    private var reviewUntil: TimeInterval = 0
    var canReview: Bool { !history.isEmpty && ProcessInfo.processInfo.systemUptime < reviewUntil && !hasDraft }
    init(test: Bool = false) {
        testing = test
        reportsFolder =
            test
            ? URL(fileURLWithPath: "build/report-check-" + UUID().uuidString, isDirectory: true)
            : URL.applicationSupportDirectory.appending(path: "Zerkalo Lab/Tests", directoryHint: .isDirectory)
        guard !test else { preparePassage(); return }
        saveTests = UserDefaults.standard.bool(forKey: "saveCompletedTests")
        if saveTests { deck.restore(from: reportsFolder) }
        let mode =
            CollectionMode(rawValue: UserDefaults.standard.string(forKey: "practiceMode") ?? "") ?? .adaptive
        let length = UserDefaults.standard.integer(forKey: "practiceLength")
        let selection = deck.draw(mode, length: PracticeDeck.lengths.contains(length) ? length : 2)
        deck.accept(selection)
        exercise = selection.text
        collection = mode
        expanded = selection.length == 4
        readSettings()
        loadWords()
        preparePassage()
        updateSource()
        if issue == nil { refreshPractice() }
        showWelcomeIfNeeded(defaults: .standard)
    }
    func showWelcomeIfNeeded(defaults: UserDefaults) {
        // Existing users who have already seen setup keep their normal launch.
        guard !settingsUnavailable, issue == nil, !keyboard.enabled, !defaults.bool(forKey: "sawKeyboardSetup")
        else { return }
        openWelcome()
    }
    func openWelcome() {
        pause()
        welcome = WelcomeLesson(hand: settings.typingHand)
        showingSetup = true
    }
    func finishWelcome(setup: Bool) {
        guard let lesson = welcome else { return }
        if settings.typingHand != lesson.hand { settings.hand = lesson.hand }
        if setup {
            updateSource()
            welcome = nil
        } else {
            if lesson.complete { page = .practice }
            showingSetup = false
        }
    }
    func updateSource() {
        guard !testing else { return }
        let state = KeyboardSetup.read()
        let choices = state.enabled ? KeyboardChoice.enabled() : []
        if choices != keyboardChoices { keyboardChoices = choices }
        if keyboard != state { keyboard = state }
    }
    func openSetup() {
        welcome = nil
        pause()
        updateSource()
        showingSetup = true
    }
    func closeSetup() {
        welcome = nil
        if !testing { UserDefaults.standard.set(true, forKey: "sawKeyboardSetup") }
        updateSource()
    }
    private var canTrainTest = true
    private var skipWord = false
    private var eligibleTrials = Set<UUID>()
    private var contributions = [UUID: PracticeSlip]()
    var freeCorrections: Int { currentTrials.filter { contributions[$0.id] != nil }.count }

    func setTarget(_ word: String, for id: UUID) {
        guard let i = trials.firstIndex(where: { $0.id == id }), trials[i].target == nil else { return }
        trials[i].target = word
        updateTraining(trials[i])
    }

    private func updateTraining(
        _ trial: Trial, selected: Bool = false, remove: Bool = false, prefix: String? = nil
    ) {
        guard eligibleTrials.contains(trial.id), let hand = trial.hand else { return }
        let old = contributions[trial.id]
        let next =
            remove || !settings.learn ? nil : PracticeSlip.detect(trial, selected: selected, prefix: prefix)
        if remove { eligibleTrials.remove(trial.id) }
        guard next != old else { return }
        var counts = settings.practiceCounts ?? [:]
        var stats = counts[hand.rawValue] ?? PracticeCounts()
        old?.adjust(&stats, by: -1)
        next?.adjust(&stats, by: 1)
        contributions[trial.id] = next
        counts[hand.rawValue] = stats.count > 0 ? stats : nil
        settings.practiceCounts = counts.isEmpty ? nil : counts
        composer.settings.practiceCounts = settings.practiceCounts
    }
    @Published var previewingProfile = false
    private var resumeAfterPreview = false
    func previewProfile() {
        resumeAfterPreview = running
        pause()
        previewingProfile = true
    }
    func closePreview() {
        if resumeAfterPreview && page == .practice && !done { focusPractice() }
        resumeAfterPreview = false
    }
    private var learningGeneration = 0
    func refreshPractice() {
        learningGeneration += 1
        guard !testing, !settingsUnavailable, saveTests, settings.learn else { return }
        let request = learningGeneration, folder = reportsFolder, cutoff = settings.forgetPracticeBefore
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let profiles = PracticeLearning.profiles(in: folder, after: cutoff)
            DispatchQueue.main.async {
                guard let self, request == self.learningGeneration, self.settings.learn, self.saveTests,
                    self.settings.forgetPracticeBefore == cutoff
                else { return }
                let next = profiles.isEmpty ? nil : profiles
                if self.settings.practiceProfiles != next { self.settings.practiceProfiles = next }
            }
        }
    }
    func readSettings(from url: URL = Settings.file) {
        do {
            let restored = try Settings.read(from: url)
            settings = restored
            settingsUnavailable = false
        } catch {
            learningGeneration += 1
            settingsUnavailable = true
            pause()
        }
    }
    func forgetCorrections() {
        guard !settingsUnavailable else { return }
        learningGeneration += 1
        settings.practiceProfiles = nil
        settings.forgetPracticeBefore = Date()
        if started && !done {
            if !exercise.isEmpty { canTrainTest = false }
            if !steps.isEmpty { skipWord = true }
        }
        settings.practiceCounts = nil
        for index in settings.rules.indices where settings.rules[index].learningSession != nil {
            settings.rules[index].setLearning(false)
        }
        eligibleTrials.removeAll()
        contributions.removeAll()
        guard !testing else { return }
        do {
            try settings.save()
            for id in settings.rules.compactMap(\.feedbackID) {
                try ChoiceStore.shared.change(id) { data, _ in data.sessions.removeAll() }
            }
            let legacy = Settings.file.deletingLastPathComponent().appending(path: "key-counts.json")
            if FileManager.default.fileExists(atPath: legacy.path) {
                try FileManager.default.removeItem(at: legacy)
            }
        } catch { issue = error.localizedDescription }
    }
    func editSession(_ id: UUID, session: UUID, change: (inout ChoiceData, Int) -> Void) throws {
        // Revoke an active session before deleting it. Coordinated writers
        // re-read its token before adding any further evidence.
        guard !testing, !settingsUnavailable,
            let index = settings.rules.firstIndex(where: { $0.feedbackID == id })
        else { throw CocoaError(.fileWriteNoPermission) }
        if settings.rules[index].learningSession == session {
            settings.rules[index].setLearning(false)
            try settings.save()
        }
        try ChoiceStore.shared.change(id) { data, _ in
            if let i = data.sessions.firstIndex(where: { $0.id == session }) {
                change(&data, i)
            }
        }
    }
    func saveSettings(previous: Settings? = nil) {
        (settings.appearance ?? .system).apply()
        guard !testing, !settingsUnavailable else { return }
        do {
            try settings.save()
            for id in previous?.rules.compactMap(\.feedbackID) ?? []
            where !settings.rules.contains(where: { $0.feedbackID == id }) {
                try ChoiceStore.shared.change(id) { _, _ in }
            }
        } catch {
            if (try? Settings.read()) == nil { readSettings() } else { issue = error.localizedDescription }
        }
    }
    func loadWords() {
        guard !CommandLine.arguments.contains("--lab-test") else { return }
        do {
            let url = Engine.shared.vocabulary
            savedWords =
                FileManager.default.fileExists(atPath: url.path)
                ? try String(contentsOf: url, encoding: .utf8) : ""
            vocabulary = savedWords
            Engine.shared.reload(force: true)
        } catch { issue = error.localizedDescription }
    }
    func saveWords() {
        guard vocabulary.count <= 20000 else { issue = "Keep the dictionary under 20,001 characters."; return }
        let url = Engine.shared.vocabulary
        do {
            try PersonalWords.update(at: url) { current in
                guard current == savedWords else {
                    throw PersonalWords.Failure(
                        "The dictionary changed in another editor. Copy your edits before reloading.")
                }
                return vocabulary
            }
            loadWords()
        } catch { issue = error.localizedDescription }
    }
    func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add app"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else {
            return
        }
        if settings.rules.contains(where: { $0.id == id }) { issue = "This app already has a rule."; return }
        settings.addRule(
            id: id,
            name: Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? url.deletingPathExtension().lastPathComponent)
    }
    var canGoBack: Bool { !past.isEmpty || savedDetail != nil }
    func export() {
        pause()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = showingTest ? "Zerkalo Test.json" : "Zerkalo Session.json"
        panel.allowedContentTypes = [.json]
        panel.message =
            (showingTest ? "This test only. " : "All practice attempts and the current draft. ")
            + "Includes typed keys, timing and suggestions. Review before sharing."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data().write(to: url, options: .atomic)
            if showingTest { testFile = url } else { sessionFile = url }
        } catch { issue = error.localizedDescription }
    }
    func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let stats = results
        let active = composer.settings
        var report = Report(
            trials: stats.trials, draft: showingTest ? [] : steps, intended: showingTest ? nil : target)
        if showingTest, let completedAt {
            report.inputs = inputs
            report.test = TestDetails(
                completedAt: completedAt,
                appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                    ?? "",
                passage: exercise, wpm: stats.wpm, rawWPM: stats.rawWPM, accuracy: stats.accuracy(false),
                keyScore: stats.keyScore, firstGuess: stats.accuracy(true), correction: active.correction,
                prediction: active.prediction,
                panels: active.panels, rightCommand: active.useThumb, doubleSpace: active.cycleSpace,
                rightShift: active.undoShift, learn: active.learn && canTrainTest)
        }
        return try encoder.encode(report)
    }
    func showReports() {
        do {
            try prepareReports()
            NSWorkspace.shared.open(reportsFolder)
        } catch { issue = error.localizedDescription }
    }
    private func prepareReports() throws {
        try FileManager.default.createDirectory(
            at: reportsFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    private func archiveTest() {
        guard saveTests, showingTest, let completedAt else { return }
        do {
            try prepareReports()
            let date = ISO8601DateFormatter().string(from: completedAt).replacingOccurrences(of: ":", with: "-")
            let url =
                automaticReport
                ?? reportsFolder.appending(path: "Zerkalo-\(date)-\(UUID().uuidString.prefix(8)).json")
            try data().write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            automaticReport = url
            testFile = url
            refreshPractice()
        } catch {
            issue =
                "Couldn’t save this test automatically. Use Export to keep a copy.\n\(error.localizedDescription)"
        }
    }
    func pause() {
        stopRecording()
        entry = WordEntry()
        pad = nil
        cancelFinish()
        if let start = inputClock {
            inputElapsed += ProcessInfo.processInfo.systemUptime - start; inputClock = nil
        }
        elapsed = duration; clock = nil
        running = false; forecast.clear(); prediction = ""; reviewUntil = 0; hint = ""; flash = ""
    }
    private var practiceSettings: Settings {
        var value = settings
        if value.correction == .disabled { value.correction = .balanced }
        return value
    }
    func start() {
        guard !settingsUnavailable, page == .practice, !running, pendingLesson == nil else { return }
        if !exercise.isEmpty && (done || !started) && !canBeginTest() { return }
        if done { lesson(exercise) }
        if !settings.learn && !exercise.isEmpty { canTrainTest = false }
        started = true
        preparePassage()
        composer.settings = practiceSettings
        running = true
        if elapsed > 0 { clock = ProcessInfo.processInfo.systemUptime }
        composer.engine.reload(force: true)
        forecast.hand = settings.typingHand
        predict()
        scheduleFinish()
    }
    func requestLesson(_ text: String) {
        request(PracticeSet(text: text))
    }
    func newPassage(_ mode: CollectionMode? = nil, length: Int? = nil) {
        request(deck.draw(mode, length: length))
    }
    func nextTest() {
        guard showingTest, canBeginTest() else { return }
        newPassage()
        focusPractice()
    }
    private func request(_ selection: PracticeSet) {
        guard !steps.isEmpty || (!exercise.isEmpty && position > 0 && !done) else { select(selection); return }
        pause(); pendingLesson = selection
    }
    func select(_ selection: PracticeSet) {
        if selection.mode != nil && selection.length != deck.length {
            expanded = selection.length == 4
        }
        deck.accept(selection)
        if !testing, let mode = selection.mode {
            UserDefaults.standard.set(mode.rawValue, forKey: "practiceMode")
            UserDefaults.standard.set(selection.length, forKey: "practiceLength")
        }
        lesson(selection.text)
        previousWPM = selection.previousWPM
        collection = selection.mode
    }
    func lesson(_ text: String) {
        pause()
        if text != exercise { collection = nil }
        previousWPM = nil
        pendingLesson = nil; started = false; testScope = false; sessionFile = nil; testFile = nil;
        completedAt = nil; automaticReport = nil
        page = .practice; exercise = text; position = 0; steps = []; composer = Composer()
        history = []; parts = []; elapsed = 0; flash = ""
        canTrainTest = true; skipWord = false
        inputs = []; offHandKeys = [:]; inputElapsed = 0; originalGuess = nil
    }
    func reset() {
        lesson(exercise)
        trials = []; selected = nil
        eligibleTrials.removeAll(); contributions.removeAll()
        deck.clearHistory()
        if saveTests && !testing { deck.restore(from: reportsFolder) }
    }
    func predict() {
        forecast.clear(); prediction = ""
        guard running, composer.oneHand, composer.raw.isEmpty, !composer.prefix.isEmpty else { return }
        composer.engine.usePractice(composer.settings.activeProfile)
        forecast.begin(composer.prefix, mode: settings.prediction)
        prediction = forecast.heads.first ?? ""
    }
    func trace(_ key: String, _ c: Composer) -> Stroke {
        let guided = !exercise.isEmpty && forecast.context == c.prefix
        return Stroke(
            ms: Int(duration * 1000), key: key, raw: fixedKeys + c.raw, preview: fixedText + c.shown,
            suggestion: fixedText + c.final,
            alternatives: c.readings.dropFirst(2).map(c.formatted),
            forecastHeads: guided ? forecast.heads : nil,
            modelAdditions: nil, confidence: c.level, reason: c.reason)
    }
    private func record(_ key: String, source: String) {
        guard !exercise.isEmpty, running, page == .practice, inputs.count < 128000 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if inputClock == nil { inputClock = now }
        inputs.append(
            PracticeInput(
                ms: Int((inputElapsed + now - (inputClock ?? now)) * 1000), word: position + 1, key: key,
                source: source))
    }
    private func cancelFinish() {
        finishTimer?.invalidate()
        finishTimer = nil
    }
    private func scheduleFinish() {
        cancelFinish()
        guard running, lastDraft, composer.raw.count >= keyHint.count else { return }
        // Allow a correction or another letter. The grace period is never part of WPM.
        // An exact mirror collision needs a choice. Don't race the reader
        // to submit a different word while the target is still on screen.
        if onTrack && alternativeTarget != nil { return }
        let matched = composer.final.lowercased() == target?.lowercased()
        let typedDuration = duration
        finishTimer = Timer.scheduledTimer(withTimeInterval: matched ? 0.6 : 1.2, repeats: false) {
            [weak self] _ in
            guard let self, self.running, self.page == .practice, self.lastDraft, !IsSecureEventInputEnabled()
            else { return }
            self.clock = nil
            self.elapsed = typedDuration
            self.commit("Auto")
        }
    }
    func press(_ key: String, source: String = "keyboard", capital: Bool = false) {
        guard running, page == .practice, !done, !IsSecureEventInputEnabled() else { return }
        let priorPosition = position
        defer {
            recording?.choice(
                self, key: capital ? "Shift + " + key : key, source: source, before: priorPosition)
        }
        if entry.active && !(entry.phase == .cycling && key == "⌘") {
            if key == "Esc" { applyEntry(.cancel); return }
            if key == "⌘" || key == "Return" || (key == "Space" && entry.phase != .editing) {
                let action = entry.activate()
                applyEntry(action)
                return
            }
            if entry.phase == .editing {
                if key == "⌫" {
                    if !entry.word.isEmpty { entry.word.removeLast() }
                } else if key.count == 1, key.first?.isLetter == true, entry.word.count < 48 {
                    entry.word += capital ? key.uppercased() : key
                }
                return
            }
            entry = WordEntry()
        }
        if exercise.isEmpty && symbolKey(key, capital: capital) { return }
        guard
            (key.count == 1 && "abcdefghijklmnopqrstuvwxyz;,./".contains(key.lowercased()))
                || ["Space", "Esc", "⌘", "⇧", "⌫", "⌥↓", "Return"].contains(key)
        else { return }
        record(capital ? "Shift + " + key : key, source: source)
        if key == "Return" && !lastDraft { return }
        // Let a guided test finish even if it crosses the session limit.
        if trials.count >= 500 && exercise.isEmpty && key != "⌫" {
            pause(); issue = "Open Results and choose New session to keep practicing."; return
        }
        if steps.count >= 256 && !["Space", "Return", "Esc", "⌫"].contains(key) {
            hint = "Press Space to finish this word"; return
        }
        hint = ""
        if key.count == 1 && settings.typingHand.other.letters.contains(key.lowercased()) {
            offHandKeys[position, default: 0] += 1
            hint = "\(key.uppercased())  →  \(composer.physicalKeys(key).uppercased())"
            return
        }
        if clock == nil { clock = ProcessInfo.processInfo.systemUptime }
        highlight(key)
        if key == "⌫" {
            cancelFinish()
            if !composer.raw.isEmpty {
                composer.back(); composer.restoreChoices(); steps.append(trace(key, composer))
                scheduleFinish()
            } else if let part = parts.popLast() {
                composer = part.input; composer.settings = practiceSettings
                // A dual-use key (such as period/X) stays in the previous draft.
                if part.mark.isEmpty { composer.back(); composer.restoreChoices() }
                steps.append(trace(key, composer))
            } else if !history.isEmpty {
                reopen(key)
            }
            return
        }
        if key == "⇧" {
            guard settings.undoShift else { return }
            if !composer.raw.isEmpty {
                composer.toggleInitial()
                steps.append(trace(key, composer))
                scheduleFinish()
            } else if canReview {
                reopen(key)
            }
            return
        }
        if key == "⌥↓" {
            if !composer.raw.isEmpty {
                composer.cycle(); steps.append(trace(key, composer))
                scheduleFinish()
            } else if canReview {
                cyclePrevious()
            }
            return
        }
        if key == "⌘" {
            guard settings.useThumb else { return }
            if composer.raw.isEmpty {
                guard !prediction.isEmpty else { if canReview { cyclePrevious() }; return }
                let word = prediction
                composer.append(composer.physicalKeys(word))
                if !composer.readings.dropFirst(2).contains(word) { composer.readings.append(word) }
                composer.choice = composer.readings.dropFirst(2).firstIndex(of: word)
                commit(key)
            } else {
                if composer.presentation == .hidden || (composer.canAddWord && composer.liveChoices == nil)
                {
                    composer.revealed = true
                } else if canAddWord && entry.focusAfterLast(composer.liveChoices) {
                    applyEntry(.redraw)
                    return
                } else {
                    composer.cycle()
                }
                steps.append(trace(key, composer))
                scheduleFinish()
            }
            return
        }
        if key == "Space" || key == "Esc" || key == "Return" {
            if hasDraft {
                commit(key)
            } else if key == "Space", canReview, settings.cycleSpace {
                cyclePrevious()
            } else if key == "Esc" {
                prediction = ""; forecast.clear()
            }
            return
        }
        guard key.count == 1, let character = key.lowercased().first, settings.typingHand.handles(character),
            composer.raw.count < 48
        else { return }
        prediction = ""
        if exercise.isEmpty && composer.startsAnotherWord(key) {
            // The next letter resolves ambiguous punctuation, just as in the keyboard.
            parts.append(Part(input: composer, mark: ""))
            composer = composer.afterMark("")
        }
        if capital {
            composer.appendCapital(key)
        } else {
            if composer.raw.isEmpty && settings.caps != .off && exercise.isEmpty {
                let previous = currentTrials.last.map { $0.chosen + " " } ?? ""
                composer.sentenceInitial = Composer.sentenceStart(before: previous + fixedText, complete: true)
            }
            composer.append(key)
        }
        if forecast.context == composer.prefix { composer.consider(forecast.heads) }
        steps.append(trace(key, composer))
        scheduleFinish()
    }
    func pick(_ index: Int) {
        guard !IsSecureEventInputEnabled() else { return }
        let priorPosition = position
        defer { recording?.choice(self, key: "Pick \(index)", source: "panel", before: priorPosition) }
        if index == WordEntry.add && canAddWord {
            let action = entry.activate()
            applyEntry(action)
            return
        }
        if index == WordEntry.context { entry.includeExample.toggle(); return }
        if index == WordEntry.cancel { entry = WordEntry(); return }
        entry = WordEntry()
        guard running, !composer.raw.isEmpty, composer.readings.indices.contains(index), index >= 2 else {
            return
        }
        record("Pick \(index-1)", source: "button")
        composer.choice = index
        if composer.editBase != nil { composer.editBase = composer.final; composer.editingInitial = false }
        steps.append(trace("Pick", composer))
        scheduleFinish()
    }
    private func commit(_ key: String) {
        cancelFinish()
        if exercise.isEmpty && key == "Space" && !composer.raw.isEmpty { composer.prepareWordCommit() }
        let c = composer
        history.append((c, parts))
        var event = trace(key, c)
        let start = fixedText, raw = draftKeys
        let output = start + composer.finish(space: true, exact: key == "Esc")
        if !parts.isEmpty { composer.prefix = "" }
        event.suggestion = output
        steps.append(event)
        let predicted = key == "⌘" && steps.count == 1
        var first = c
        first.choice = nil
        let guess = predicted || c.raw.isEmpty ? output : start + c.formatted(c.readings[1])
        trials.append(
            Trial(
                target: target, raw: predicted ? "" : raw, guess: originalGuess ?? guess, chosen: output,
                confidence: predicted ? "Next word" : first.level,
                reason: predicted ? "Next word" : first.reason, steps: steps, duration: duration,
                hand: c.settings.typingHand,
                offHandKeys: offHandKeys[position, default: 0]))
        if parts.isEmpty, settings.learn, !skipWord, !predicted, key != "Esc", let trial = trials.last {
            eligibleTrials.insert(trial.id)
            if exercise.isEmpty {
                updateTraining(trial, selected: c.choice != nil && c.editBase == nil, prefix: c.prefix)
            }
        }
        parts = []; originalGuess = nil; skipWord = false
        steps = []; position += 1
        clock = nil; elapsed = 0; reviewUntil = ProcessInfo.processInfo.systemUptime + 2
        if done {
            deck.learn(Array(currentTrials))
            completedAt = Date()
            testScope = true
            page = .results
            if saveTests {
                archiveTest()
            } else if canTrainTest {
                for trial in currentTrials { updateTraining(trial) }
            }
        } else {
            clock = ProcessInfo.processInfo.systemUptime; predict()
        }
    }
    private func reopen(_ key: String) {
        guard let old = history.popLast(), let trial = trials.popLast() else { return }
        skipWord = !eligibleTrials.contains(trial.id) || trial.hand != settings.typingHand
        updateTraining(trial, remove: true)
        originalGuess = trial.guess
        position -= 1
        forecast.clear(); prediction = ""; composer = old.input; parts = old.parts;
        composer.settings = practiceSettings; elapsed = trial.duration + duration;
        clock = ProcessInfo.processInfo.systemUptime
        if !parts.isEmpty {
            steps = trial.steps + [trace(key, composer)]
            return
        }
        // Preserve the difference between an automatic fallback and an
        // explicit literal choice. Escape can produce the same output.
        if composer.final != trial.chosen || trial.steps.last?.key == "Esc" {
            if let choice = composer.readings.dropFirst(2).firstIndex(where: {
                composer.formatted($0) == trial.chosen
            }) {
                composer.choice = choice
            } else {
                composer.readings.append(trial.chosen)
                composer.choice = composer.readings.count - 1
            }
        }
        composer.reopenChoices()
        steps = trial.steps + [trace(key, composer)]
    }
    private func cyclePrevious() {
        guard history.last?.parts.isEmpty == true, var old = history.last?.input, old.suggestions != nil,
            var trial = trials.popLast()
        else { return }
        old.cycle(); history[history.count - 1].input = old; trial.chosen = old.final
        var event = trace("Cycle", old); event.ms += Int(trial.duration * 1000)
        trial.duration += duration; trial.steps.append(event)
        trials.append(trial)
        composer = old; _ = composer.finish(space: true)
        composer.settings = practiceSettings
        if exercise.isEmpty { updateTraining(trial, selected: true, prefix: old.prefix) }
        elapsed = 0; clock = ProcessInfo.processInfo.systemUptime;
        reviewUntil = ProcessInfo.processInfo.systemUptime + 2
        predict()
    }
}
