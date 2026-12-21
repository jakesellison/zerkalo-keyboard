import SwiftUI
import AppKit

struct AppIcon: View {
    let bundleID: String
    let size: CGFloat
    @State private var icon: NSImage?
    static func resolve(_ id: String) -> NSImage? {
        if let image = NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.icon {
            return image
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon).resizable().interpolation(.high)
            } else {
                Image(systemName: "app.dashed").resizable().foregroundStyle(muted).padding(4)
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
            .task(id: bundleID) { icon = Self.resolve(bundleID) }
    }
}

// The keyboard replaces its JSON file atomically. Watch the directory so a
// replacement doesn't invalidate the next update. No typing data is broadcast.
final class SessionWatcher {
    private let source: DispatchSourceFileSystemObject
    init?(directory: URL, changed: @escaping () -> Void) {
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
        } catch { return nil }
        let fd = open(directory.path, O_EVTONLY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler(handler: changed)
        source.setCancelHandler { close(fd) }
        source.resume()
    }
    deinit { source.cancel() }
}

struct AppFeedbackControls: View {
    @Binding var rule: AppRule
    let model: LabModel
    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            HStack(spacing: 16) {
                Toggle("Learn for 24h", isOn: Binding(get: { rule.isLearning }, set: { rule.setLearning($0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .disabled(!rule.allowsFeedback)
                    .accessibilityLabel("Learn for 24h in " + rule.name)
                    .help(
                        rule.allowsFeedback
                            ? "Keep suggestion activity on this Mac for 24 hours."
                            : "Learning unavailable for this app"
                    )
                    .frame(width: 110).settingsTarget("learn-" + rule.id)
                Group {
                    if rule.feedbackID != nil {
                        Button {
                            model.showSessions(for: rule.id)
                        } label: {
                            HStack(spacing: 6) {
                                if rule.isLearning, let end = rule.learningEnd {
                                    let minutes = max(1, Int(ceil(end.timeIntervalSince(context.date) / 60)))
                                    let hours = minutes >= 60 ? String(minutes / 60) + "h " : ""
                                    let remainder = minutes % 60 == 0 ? "" : String(minutes % 60) + "m "
                                    Text(hours + remainder + "left")
                                        .monospacedDigit().foregroundStyle(ink).help(end.formatted())
                                } else {
                                    Text("View sessions")
                                }
                                Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                            }.padding(.horizontal, 3)
                        }.buttonStyle(QuietButton()).help("Open learning sessions for " + rule.name)
                            .accessibilityLabel("Learning sessions for " + rule.name)
                    } else {
                        Text("—").foregroundStyle(muted).padding(.trailing, 3)
                    }
                }.frame(width: 132, alignment: .trailing).settingsTarget("history-" + rule.id)
            }.lineLimit(1).font(.system(size: 12))
        }
    }
}

struct LearningSessions: View {
    @ObservedObject var m: LabModel
    var body: some View {
        let apps = m.settings.rules.filter { $0.feedbackID != nil }
        let current = apps.first { $0.id == m.sessionApp } ?? apps.first(where: { $0.isLearning }) ?? apps.first
        if let current, let index = m.settings.rules.firstIndex(where: { $0.id == current.id }) {
            ChoiceReport(rule: $m.settings.rules[index], model: m).id(current.id)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "waveform.path.ecg").font(.system(size: 24)).foregroundStyle(muted)
                Text("No learning sessions").font(.headline)
                Button("Choose an app") { m.page = .rules }.buttonStyle(Action(primary: true))
            }.frame(maxWidth: .infinity).padding(.vertical, 64)
        }
    }
}

// The same versioned identifiers used by the decoder. Only alternatives
// sharing the exact physical sequence can replace a learned choice.
struct SessionChoice: Identifiable {
    static let words: [String] = {
        guard let url = Bundle.main.url(forResource: "words", withExtension: "txt"),
            let contents = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return contents.split(separator: " ").prefix(10000).map(String.init)
    }()
    static let matches = Dictionary(grouping: words.indices) {
        Composer.keys(for: words[$0], hand: .right)
    }
    let id: String
    let hand: TypingHand
    var keys: String { Composer.keys(for: word, hand: hand) }
    let previous: String?
    let word: String
    let count: Int
    let alternatives: [Int]
    private let key: String
    func replacingWord(with index: Int) -> String { key + String(index + 1) }
    init?(_ id: String, count: Int) {
        let parts = id.split(separator: ".")
        guard count > 0, parts.count == 4, parts[1] == "v1",
            let layout = TypingHand(rawValue: String(parts[0])),
            let prior = Int(parts[2]), let selected = Int(parts[3]),
            (0...Self.words.count).contains(prior), (1...Self.words.count).contains(selected)
        else { return nil }
        self.id = id
        self.count = count
        hand = layout
        key = parts.dropLast().joined(separator: ".") + "."
        // Zero means the decoder had no prior word, which can also
        // happen when an editor starts a new composition mid-sentence.
        let priorWord = prior == 0 ? nil : Self.words[prior - 1]
        previous = priorWord == "i" ? "I" : priorWord
        word = Self.words[selected - 1]
        let group = Self.matches[Composer.keys(for: word, hand: .right)] ?? []
        alternatives = group.filter { $0 != selected - 1 }
    }
    static func rows(_ votes: [String: Int]) -> [SessionChoice] {
        votes.compactMap { SessionChoice($0.key, count: $0.value) }.sorted { a, b in
            if a.count != b.count { return a.count > b.count }
            if a.word != b.word { return a.word < b.word }
            if a.previous != b.previous { return (a.previous ?? "") < (b.previous ?? "") }
            return a.id < b.id
        }
    }
}

struct SessionChoiceList: View {
    let rows: [SessionChoice]
    let active: Bool
    let change: (String, String?) -> Void

    private func editMenu(_ row: SessionChoice) -> some View {
        Menu {
            ForEach(row.alternatives, id: \.self) { index in
                Button("Change " + (row.count == 1 ? "" : "one ") + "to “" + SessionChoice.words[index] + "”") {
                    change(row.id, row.replacingWord(with: index))
                }
            }
            Divider()
            Button(row.count == 1 ? "Remove choice" : "Remove one choice", role: .destructive) {
                change(row.id, nil)
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 28, height: 28)
        }.menuStyle(.button).menuIndicator(.hidden).buttonStyle(QuietButton())
            .accessibilityLabel("Edit choices for " + row.word).help("Edit choices for " + row.word)
    }

    private func line(_ row: SessionChoice) -> some View {
        let alternatives = row.alternatives.map { SessionChoice.words[$0] }.joined(separator: ", ")
        let context = row.previous.map { "After “" + $0 + "”" } ?? "No previous word recorded"
        let detail = context + (alternatives.isEmpty ? "" : "\nSame keys · " + alternatives)
        let count = row.count.formatted() + (row.count == 1 ? " pick" : " picks")
        return HStack(spacing: 12) {
            HStack(spacing: 4) {
                if let previous = row.previous {
                    Text(previous).foregroundStyle(muted).truncationMode(.head)
                }
                Text(row.word).foregroundStyle(ink).fontWeight(.semibold).layoutPriority(1)
            }
            .font(.system(size: 14)).lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(row.word + ". " + detail)
            KeySequence(keys: row.keys, progress: row.keys.count)
                .frame(maxWidth: 181, alignment: .trailing)
            Text(row.count.formatted() + "×").caption().monospacedDigit()
                .frame(minWidth: 38, alignment: .trailing).accessibilityLabel(count)
            if !active { editMenu(row) }
        }.frame(height: 46).padding(.trailing, 10)
            .contentShape(Rectangle()).help(detail + "\n" + count)
    }

    var body: some View {
        let groups = Dictionary(grouping: rows, by: \.hand)
        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            ForEach([TypingHand.right, .left], id: \.rawValue) { hand in
                if let items = groups[hand] {
                    SwiftUI.Section {
                        ForEach(items) { row in
                            line(row)
                            Divider()
                        }
                    } header: {
                        HStack(spacing: 6) {
                            Image(systemName: "hand.raised").scaleEffect(x: hand == .right ? -1 : 1)
                                .accessibilityHidden(true)
                            Text(hand.rawValue + " hand")
                            Spacer()
                        }.caption().frame(height: 30).background(canvas)
                    }
                }
            }
        }
    }
}

struct ChoiceReport: View {
    var store = ChoiceStore.shared
    @Binding var rule: AppRule
    let model: LabModel
    @State private var data = ChoiceData()
    @State private var issue = false
    @State private var activeSession: UUID?
    @State private var deleting: ChoiceSession?
    @State private var selected: UUID?
    private enum Section { case activity, choices }
    @State private var section: Section = .activity
    @State private var watcher: SessionWatcher?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var foreground = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    private func read() {
        guard let id = rule.feedbackID else { return }
        activeSession = rule.isLearning ? rule.learningSession : nil
        do {
            var fresh = try store.read(id)
            fresh.update(rule) { _ in }
            if data != fresh { data = fresh }
            if !fresh.sessions.contains(where: { $0.id == selected }) { selected = fresh.sessions.first?.id }
            issue = false
        } catch { issue = true }
    }
    private func change(_ session: ChoiceSession, _ block: (inout ChoiceData, Int) -> Void) {
        guard let id = rule.feedbackID else { return }
        do {
            try model.editSession(id, session: session.id, change: block)
            read()
        } catch { issue = true }
    }
    func number(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).caption()
            Text(value).font(.system(size: 21, weight: .medium)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func title(_ run: ChoiceSession) -> String {
        run.started.formatted(date: .abbreviated, time: .shortened)
            + (rule.isLearning && run.id == rule.learningSession ? " · Active" : "")
    }
    @ViewBuilder private func choices(_ run: ChoiceSession, active: Bool) -> some View {
        let rows = SessionChoice.rows(run.votes)
        if rows.isEmpty {
            empty("No word choices yet", icon: "list.bullet")
        } else {
            SessionChoiceList(rows: rows, active: active) { old, new in
                change(run) { data, i in data.sessions[i].vote(new, replacing: old) }
            }
        }
    }
    private func empty(_ label: String, icon: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 20))
            Text(label)
        }.foregroundStyle(muted).frame(maxWidth: .infinity, minHeight: 165)
    }
    private func actions(_ run: ChoiceSession) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if run.recent.isEmpty {
                empty(
                    rule.isLearning && rule.learningSession == run.id
                        ? "Waiting for typing in " + rule.name : "No recent activity", icon: "keyboard")
            }
            ForEach(run.recent) { trace in
                ActivityLine(trace: trace)
                Divider()
            }
        }.animation(reduced ? nil : .easeOut(duration: 0.16), value: run.recent.first?.id)
    }
    private var appPicker: some View {
        let apps = model.settings.rules.filter { $0.feedbackID != nil }
        return HStack(spacing: 8) {
            AppIcon(bundleID: rule.id, size: 35)
            if apps.count > 1 {
                Menu {
                    ForEach(apps) { candidate in
                        Button {
                            model.sessionApp = candidate.id
                        } label: {
                            if rule.id == candidate.id {
                                Label(candidate.name, systemImage: "checkmark")
                            } else {
                                Text(candidate.name)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(rule.name).lineLimit(1).truncationMode(.middle)
                        Image(systemName: "chevron.down").font(.system(size: 10))
                    }
                }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("Choose app")
            } else {
                Text(rule.name).lineLimit(1).truncationMode(.middle)
            }
        }.font(.system(size: 16, weight: .semibold))
    }
    private func header(_ run: ChoiceSession, active: Bool) -> some View {
        HStack(spacing: 12) {
            appPicker
            if active {
                HStack(spacing: 5) {
                    Circle().fill(foreground == rule.id ? mint : muted).frame(width: 6, height: 6)
                    Text(foreground == rule.id ? "Live" : "Learning on").caption()
                }.fixedSize()
            }
            Spacer(minLength: 4)
            if data.sessions.count > 1 {
                Picker("Session", selection: $selected) {
                    ForEach(data.sessions) { item in Text(title(item)).tag(Optional(item.id)) }
                }.labelsHidden().controlSize(.small).frame(width: 222)
            } else {
                Text(run.started.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                    .caption().fixedSize().help("Started " + run.started.formatted())
            }
            if active {
                Button {
                    rule.setLearning(false)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "stop.fill").font(.system(size: 9))
                        Text("Stop")
                    }
                }.buttonStyle(Action()).help("Stop learning").accessibilityLabel("Stop learning")
            } else {
                Button("App rules") { model.page = .rules }.buttonStyle(Action())
            }
        }
    }
    private func detail(_ run: ChoiceSession) -> some View {
        let active = rule.isLearning && activeSession == run.id
        let total = run.totals

        return VStack(alignment: .leading, spacing: 16) {
            header(run, active: active)
            Divider()
            HStack {
                number("Accepted", total.accepted.formatted())
                    .contentTransition(.numericText())
                    .animation(reduced ? nil : .easeOut(duration: 0.14), value: total.accepted)
                    #if SETTINGS_TEST
                        .settingsTarget("session-accepted-" + String(total.accepted)).id(total.accepted)
                    #endif
                number("Cycles", total.cycles.formatted())
                number("Revisited", total.revisited.formatted())
                number(
                    "Median time",
                    run.typicalMS.map { String(format: "%.2f s", $0 / 1000) } ?? "—"
                )
                .help("Recent completed words only. Excludes next-word accepts and times over 10 seconds.")
            }
            Picker("Show", selection: $section) {
                Text("Activity").tag(Section.activity)
                Text("Choices · " + run.votes.values.reduce(0, +).formatted()).tag(Section.choices)
            }.labelsHidden().pickerStyle(.segmented)
            ScrollView {
                switch section {
                case .activity: actions(run)
                case .choices: choices(run, active: active)
                }
            }.frame(maxHeight: .infinity).id(run.id).id(section).scrollIndicators(.automatic)
            Divider()
            HStack(spacing: 10) {
                Button {
                    deleting = run
                } label: {
                    Image(systemName: "trash").frame(width: 28, height: 28)
                }.buttonStyle(QuietButton()).help("Delete session…").accessibilityLabel("Delete session")
                if section == .choices && active && !run.votes.isEmpty {
                    Label("Read only", systemImage: "lock").caption()
                        .help("Stop learning to edit choices")
                } else {
                    Text(
                        model.settings.forApp(rule.id).useLearnedCorrections
                            ? "Assistance on" : "Assistance off"
                    ).caption()
                }
                Spacer()
                Label(section == .choices ? "30 days" : "24 hours", systemImage: "clock")
                    .caption().help(section == .choices ? "Choices are kept for 30 days" : "Activity is kept for 24 hours")
                    .accessibilityLabel(section == .choices ? "Choices kept for 30 days" : "Activity kept for 24 hours")
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if issue { Text("Couldn’t access local learning sessions.").foregroundStyle(coral) }
            if let run = data.sessions.first(where: { $0.id == selected }) {
                detail(run)
            } else {
                HStack {
                    appPicker
                    Spacer()
                    Button("App rules") { model.page = .rules }.buttonStyle(Action())
                }
                empty("No sessions yet", icon: "clock")
            }
        }.padding(.vertical, 8).frame(maxWidth: .infinity).background(canvas).foregroundStyle(ink)
            .onReceive(
                NSWorkspace.shared.notificationCenter.publisher(
                    for: NSWorkspace.didActivateApplicationNotification)
            ) { _ in
                foreground = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            }
            .onAppear {
                if let id = rule.feedbackID {
                    let directory = store.file(id).deletingLastPathComponent()
                    watcher = SessionWatcher(directory: directory) { read() }
                }
                read()
            }
            .onDisappear { watcher = nil }
            .task {
                // Expiration and fallback when folder observation isn't available.
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(watcher == nil ? 1 : 15)) } catch { return }
                    read()
                }
            }
            .alert(
                "Delete this learning session?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { run in
                Button("Delete session", role: .destructive) {
                    change(run) { data, i in data.sessions.remove(at: i) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("This removes its learned choices and activity. Dictionary entries stay saved.")
            }
    }
}

private struct ActivityLine: View {
    let trace: ChoiceTrace
    private var label: String {
        switch trace.resolution {
        case .deleted: return "Deleted"
        case .dictionary: return "Added to dictionary"
        case .ended: return "Left editing"
        case .kept: return "Kept word"
        case .replaced: return "Replaced"
        case nil: break
        }
        switch trace.steps.last?.action {
        case .reopen: return "Reopened"
        case .undo: return "Undone"
        case .cycle: return trace.finished ? "Changed" : "Cycling"
        case .revise: return "Editing"
        case .click: return "Selected"
        case .original: return "Original"
        case .reveal: return "Choices shown"
        case .prediction: return "Next word"
        default: return trace.revisited ? "Revised" : trace.changed ? "Changed" : "Accepted"
        }
    }
    private var symbol: String {
        if trace.revisited { return "arrow.uturn.backward" }
        if trace.cycles > 0 { return "arrow.triangle.2.circlepath" }
        if trace.steps.last?.action == .prediction { return "arrow.right.to.line" }
        return trace.finished ? "checkmark" : "pencil"
    }
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 18).foregroundStyle(muted)
            Text(label).fontWeight(.medium)
            if !trace.group.isEmpty {
                Text(trace.group.joined(separator: " / ")).caption().lineLimit(1)
            } else if trace.cycles > 0 {
                Text(String(trace.cycles) + (trace.cycles == 1 ? " cycle" : " cycles")).caption()
            }
            Spacer()
            if trace.steps.last?.action != .prediction {
                Capsule().fill(softFill).frame(width: 90, height: 4)
                    .overlay(alignment: .leading) {
                        Capsule().fill(muted).frame(
                            width: max(3, min(90, Double(trace.elapsedMS) * 0.03)), height: 4)
                    }.accessibilityHidden(true)
                Text(String(format: "%.2f s", Double(trace.elapsedMS) / 1000)).caption()
                    .monospacedDigit().frame(width: 65, alignment: .trailing)
            }
        }.padding(.trailing, 12).frame(height: 39).font(.system(size: 13))
            .help(
                trace.steps.map { step in
                    step.action.rawValue.capitalized + (step.rank.map { " #" + String($0) } ?? "") + " · "
                        + String(step.ms) + " ms"
                }.joined(separator: "  →  "))
    }
}
