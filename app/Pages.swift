import SwiftUI

struct Exercises: View {
    @ObservedObject var m: LabModel
    var body: some View {
        let focus = m.deck.focus
        KeyDrills(m: m)
        Divider()
        HStack {
            Text("Collections").font(.headline)
            Spacer()
            Text("\(PracticeDeck.pairs.count*2) sentences").caption()
        }
        VStack(spacing: 0) {
            ForEach(CollectionMode.allCases, id: \.self) { mode in
                let sample = PracticeDeck.pairs.first { $0.mode == mode }?.lines.first
                Button {
                    m.newPassage(mode)
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: mode.icon).frame(width: 28).font(.title3)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(mode.rawValue).font(.system(size: 14, weight: .semibold)).foregroundStyle(ink)
                            if mode == .adaptive {
                                Text(
                                    focus.isEmpty
                                        ? "Based on your misses, edits and timing"
                                        : "Focus on " + focus.joined(separator: ", "))
                            } else {
                                Text(sample ?? "A mix from all four collections")
                            }
                        }.lineLimit(1)
                        Spacer()
                        if sample != nil {
                            Text("\(PracticeDeck.pairs.filter{$0.mode==mode}.count*2) sentences").caption()
                                .fixedSize()
                        }
                        Image(systemName: "chevron.right")
                    }.padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
                }.buttonStyle(QuietButton())
                if mode == .mix { Divider() }
            }
        }
        Divider()
        Text("Drills").font(.headline).padding(.top, 8)
        VStack(spacing: 4) {
            lesson("Warm up", "hello world this is a test", "sun.min")
            lesson(
                "Repeated keys",
                "we should also work on the bright light in our room before we turn off the screen", "repeat")
            lesson("Along the river", LabModel.passage, "water.waves")
            lesson("Next words", "can you take a look at this", "text.cursor")
            lesson("Same keys, different words", "i would love to see the world", "arrow.left.arrow.right")
            lesson("Longer words", "perfect adaptive functionality optimizations", "ruler")
            let tricky = m.misses.prefix(5)
            if !tricky.isEmpty { lesson("Tricky words", tricky.joined(separator: " "), "arrow.clockwise") }
        }
    }
    @ViewBuilder func lesson(_ title: String, _ text: String, _ icon: String) -> some View {
        Button {
            m.requestLesson(text)
        } label: {
            HStack(spacing: 16) {
                Image(systemName: icon).foregroundColor(ink).frame(width: 28).font(.title3)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(ink)
                    Text(text).foregroundColor(muted).lineLimit(1)
                }
                Spacer()
                Text("\(text.split(separator:" ").count) words").caption().fixedSize()
                Image(systemName: "chevron.right").foregroundColor(muted)
            }.padding(14).contentShape(Rectangle())
        }.buttonStyle(QuietButton())
        Divider()
    }
}
struct ResultsView: View {
    @ObservedObject var m: LabModel
    var body: some View {
        if m.trials.isEmpty {
            VStack(spacing: 14) {
                Image(systemName: "chart.bar").font(.system(size: 26)).foregroundStyle(muted)
                Text("No attempts this session").font(.headline)
                Button("View saved tests") { m.showArchive() }.buttonStyle(Action())
                Button("Open Practice") { m.page = .practice }.buttonStyle(Action(primary: true))
            }.frame(maxWidth: .infinity).padding(.vertical, 100)
        } else {
            results
        }
    }
    @ViewBuilder var results: some View {
        let stats = m.results
        if !m.done {
            HStack {
                Text("Full session").font(.headline)
                Spacer()
                Button("Resume practice") {
                    m.page = .practice; m.focusPractice()
                }.buttonStyle(Action())
            }
        }
        if m.done {
            HStack(spacing: 12) {
                FieldMenu(title: "Results", value: m.testScope ? "This test" : "Full session") {
                    Picker("Results", selection: $m.testScope) {
                        Text("This test").tag(true)
                        Text("Full session").tag(false)
                    }.labelsHidden().pickerStyle(.inline)
                }
                Spacer()
                if m.showingTest {
                    Button("Edit last word") { m.editLastWord() }.buttonStyle(QuietButton())
                    Button {
                        m.retryTest()
                    } label: {
                        Label("Try again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(Action()).keyboardShortcut(.return, modifiers: .command)
                    Button {
                        m.nextTest()
                    } label: {
                        Label("Next test", systemImage: "arrow.right")
                    }
                    .buttonStyle(Action(primary: true)).keyboardShortcut(.return, modifiers: [])
                }
            }
        }
        if m.showingTest, let baseline = m.previousWPM, let speed = Int(stats.wpm) {
            let delta = speed - baseline
            Text(
                delta == 0
                    ? "Same speed as your previous run"
                    : "\(delta>0 ? "+":"")\(delta) WPM compared with your previous run (\(baseline) WPM)"
            ).caption()
        }
        ResultContent(m: m, stats: stats, session: !m.showingTest)
    }
}

struct ResultContent: View {
    @ObservedObject var m: LabModel
    let stats: LabResults
    let session: Bool
    var body: some View {
        HStack(spacing: 12) {
            metric("WPM", stats.wpm).help("Correct words, including spaces. Five characters count as one word.")
            if !stats.guided.isEmpty {
                metric("Raw WPM", stats.rawWPM).help("All accepted words, including misses.")
                metric("Word accuracy", stats.accuracy(false)).help(
                    "Share of labeled words matching their targets.")
                let keys = stats.keyScore
                metric("Key accuracy", keys.label).help(keys.help).accessibilityHint(keys.help)
            } else {
                metric("Words", String(stats.trials.count))
            }
            metric("Time", stats.elapsed).help("Active typing time, excluding pauses.")
            metric("Keys saved", "\(stats.trials.reduce(0){$0+$1.saved})")
        }
        if stats.wpm != "—" {
            SpeedChart(samples: stats.speeds, session: session) { trial in m.selected = trial }
        }
        if !stats.guided.isEmpty {
            HStack(spacing: 10) {
                Text("\(stats.guided.filter{$0.finalHit==true}.count) of \(stats.guided.count) matched")
                Text("·")
                Text("\(stats.accuracy(true)) on the first guess")
                Spacer()
                let tricky = stats.misses.prefix(5)
                if !tricky.isEmpty {
                    Button("Review tricky words") {
                        m.requestLesson(tricky.joined(separator: " "))
                    }.buttonStyle(Action()).help(tricky.joined(separator: ", "))
                }
            }.caption()
        }
        let trouble = session ? stats.missedKeys : []
        if let peak = trouble.first?.1 {
            DisclosureGroup("Trouble spots") {
                ForEach(trouble.prefix(5), id: \.0) { pair in
                    Button {
                        if let key = pair.0.first { m.drill(key) }
                    } label: {
                        HStack {
                            Text(pair.0.uppercased()).mono().frame(width: 24)
                            GeometryReader { g in
                                Capsule().fill(ink).frame(width: g.size.width * CGFloat(pair.1) / CGFloat(peak))
                            }.frame(height: 6)
                            Text("\(pair.1)").mono().frame(width: 28)
                            Image(systemName: "chevron.right")
                        }.contentShape(Rectangle())
                    }.buttonStyle(QuietButton()).help("Practice the \(pair.0.uppercased()) key")
                }
            }.padding(.vertical, 8).help(
                "The first key you needed where your typing went off track, including corrected attempts.")
        }
        Divider()
        AttemptList(m: m, results: stats, session: session).id(session)
    }
    func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).caption().lineLimit(1)
            Text(value).font(.system(size: 26, weight: .medium)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
    }
}
struct Preferences: View {
    @ObservedObject var m: LabModel
    private func choice<Value>(_ title: String, _ detail: String, _ selection: Binding<Value>) -> some View
    where Value: CaseIterable & RawRepresentable & Hashable, Value.RawValue == String {
        row(title, detail) { choiceMenu(title, selection) }.frame(minHeight: 35)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            choice(
                "Appearance", "",
                Binding(get: { m.settings.appearance ?? .system }, set: { m.settings.appearance = $0 }))
            Divider()
            choice(
                "Typing hand", "Use this side of the keyboard for one-handed typing.",
                Binding(get: { m.settings.typingHand }, set: { m.settings.hand = $0 }))
            Divider()
            choice(
                "Corrections", "Careful requires exact matches. Bold repairs more typos.",
                $m.settings.correction)
            Divider()
            choice(
                "Next words", "Phrases + AI uses Apple’s on-device model when available.",
                $m.settings.prediction)
            Divider()
            choice("Suggestion panel", "Adaptive shows more choices for uncertain words.", $m.settings.panels)
        }.padding(.vertical, 8)
        Text("Shortcuts").font(.headline)
        VStack(alignment: .leading, spacing: 14) {
            toggle(
                m.settings.typingHand.rawValue + " Command",
                "Reveal choices, cycle or accept a gray next word.", $m.settings.useThumb)
            Divider()
            toggle(
                m.settings.typingHand.rawValue + " Option",
                "Tap for numbers and punctuation. Tap Shift for more symbols.",
                Binding(get: { m.settings.symbolShortcut != false }, set: { m.settings.symbolShortcut = $0 }))
            Divider()
            toggle("Double Space", "Cycle the previous word for two seconds.", $m.settings.cycleSpace)
            Divider()
            toggle(
                m.settings.typingHand.rawValue + " Shift",
                "Tap to change the first letter’s case. Tap after Space to undo.", $m.settings.undoShift)
        }.padding(.vertical, 8)
    }
}
@ViewBuilder func row<Control: View>(_ title: String, _ detail: String, @ViewBuilder action: () -> Control)
    -> some View
{
    HStack(spacing: 30) {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 14, weight: .medium))
            if !detail.isEmpty { Text(detail).caption().fixedSize(horizontal: false, vertical: true) }
        }
        Spacer()
        action()
    }
}
func toggle(_ title: String, _ detail: String, _ binding: Binding<Bool>) -> some View {
    row(title, detail) {
        Toggle(title, isOn: binding).toggleStyle(.switch).labelsHidden().controlSize(.small)
            .settingsTarget("switch-" + title)
    }
}
struct DictionaryView: View {
    @ObservedObject var m: LabModel
    @State private var confirm = false
    @State private var cleared = false
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            row("Personal words and phrases", "One per line. Use a phrase to prefer a word in context.") {
                Text("\(m.vocabulary.count.formatted()) / 20,000").font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(m.vocabulary.count > 20000 ? coral : muted)
            }
            TextEditor(text: $m.vocabulary).font(.system(size: 14)).scrollContentBackground(.hidden)
                .focused($focused).accessibilityLabel("Personal words and phrases")
                .frame(height: 150).padding(12)
                .background(plate, in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8).strokeBorder(focused ? muted : line).allowsHitTesting(
                        false)
                )
                .contentShape(Rectangle()).onTapGesture { focused = true }
                .settingsTarget("dictionary-editor")
            HStack(spacing: 8) {
                Text(m.dirty ? "Unsaved changes" : "Saved on this Mac").caption().help(
                    "FoldPractice/writing.txt")
                Spacer()
                Button(m.dirty ? "Discard edits" : "Reload") { m.loadWords() }.buttonStyle(Action())
                Button("Save changes") { m.saveWords() }.buttonStyle(Action(primary: true))
                    .disabled(!m.dirty || m.vocabulary.count > 20000).settingsTarget("dictionary-save")
            }
            Divider().padding(.vertical, 6)
            toggle(
                "Learn corrections", "Learn from Guided and Free typing on this Mac.",
                Binding(
                    get: { m.settings.learn },
                    set: { value in
                        var settings = m.settings
                        settings.learnedAssistance = settings.useLearnedCorrections
                        settings.learn = value
                        m.settings = settings
                    }))
            Divider()
            toggle(
                "Learned assistance", "Use your learned patterns in Practice and other apps.",
                $m.settings.useLearnedCorrections)
            Divider()
            let hand = m.settings.typingHand.rawValue
            let stats = m.settings.practiceCounts?[hand] ?? PracticeCounts()
            let profile = stats.applying(to: m.settings.practiceProfiles?[hand])
            let summary =
                profile.count == 0 && stats.count > 0
                ? "\(stats.count) \(stats.count==1 ? "correction":"corrections") counted. Patterns appear after repeated slips."
                : profile.description
            row(
                hand + " hand",
                cleared && profile.count == 0 && stats.count == 0
                    ? "Cleared. New practice starts fresh." : summary
            ) {
                Button("Forget all…") { confirm = true }.buttonStyle(Action()).settingsTarget(
                    "dictionary-forget")
            }
        }.padding(.vertical, 8)
            .alert("Forget learned corrections?", isPresented: $confirm) {
                Button("Cancel", role: .cancel) {}
                Button("Forget all", role: .destructive) {
                    m.forgetCorrections(); cleared = true
                }
            } message: {
                Text("Clears patterns for both hands. Your dictionary and History stay intact.")
            }
    }
}
struct Rules: View {
    @ObservedObject var m: LabModel
    private func column(_ title: String) -> some View {
        Text(title).padding(.horizontal, 10).frame(width: 165, alignment: .leading)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            row("Per-app settings", "") {
                Button("Add app…") { m.addApp() }.buttonStyle(Action(primary: true)).settingsTarget("add-app")
            }
            HStack(spacing: 12) {
                Text("Application").frame(maxWidth: .infinity, alignment: .leading)
                column("Corrections")
                column("Next words")
            }.caption().padding(.top, 12)
            Divider()
            ForEach($m.settings.rules) { $rule in
                HStack(spacing: 12) {
                    Text(rule.name).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(
                        .middle
                    )
                    .frame(maxWidth: .infinity, alignment: .leading).help(rule.id)
                    Button {
                        let id = rule.id
                        m.settings.rules.removeAll { $0.id == id }
                    } label: {
                        Image(systemName: "minus.circle").frame(width: 28, height: 28)
                    }
                    .buttonStyle(QuietButton()).help("Remove rule").accessibilityLabel(
                        "Remove rule for " + rule.name)
                    choiceMenu(rule.name + " corrections", $rule.correction)
                    choiceMenu(
                        rule.name + " next words",
                        rule.correction == .disabled ? Binding<Prediction>.constant(.off) : $rule.prediction
                    )
                    .disabled(rule.correction == .disabled)
                }
                Divider()
            }
            HStack(spacing: 12) {
                Button {
                    m.page = .typing
                } label: {
                    HStack(spacing: 6) {
                        Text(m.settings.rules.isEmpty ? "All apps" : "All other apps").font(
                            .system(size: 14, weight: .medium))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(QuietButton()).help("Edit typing defaults")
                column(m.settings.correction.rawValue)
                column(m.settings.correction == .disabled ? "Off" : m.settings.prediction.rawValue)
            }.foregroundStyle(muted)
        }.padding(.vertical, 8)
    }
}

private extension PracticeProfile {
    var description: String {
        var labels = substitutions.keys.sorted().map { token in
            String(token.suffix(1)).uppercased() + " → " + String(token.prefix(1)).uppercased()
        }
        labels += omissions.values.sorted().map { "Suggest “" + $0 + "”" }
        if missedRepeats { labels.append("Repeated keys") }
        return labels.isEmpty
            ? "Repeated slips in Practice will appear here." : labels.joined(separator: "   ·   ")
    }
}
