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
                        Text(mode.rawValue).font(.system(size: 14, weight: .medium)).foregroundStyle(ink)
                            .frame(width: 82, alignment: .leading)
                        if mode == .adaptive {
                            Text(focus.isEmpty ? "Your practice patterns" : focus.joined(separator: "   "))
                                .caption()
                        } else if let sample {
                            Text(sample).caption()
                        } else {
                            HStack(spacing: 11) {
                                ForEach(
                                    CollectionMode.allCases.filter { $0 != .adaptive && $0 != .mix }, id: \.self
                                ) { category in
                                    Image(systemName: category.icon).accessibilityLabel(category.rawValue)
                                }
                            }.foregroundStyle(muted)
                        }
                        Spacer()
                        if sample != nil {
                            let count = PracticeDeck.pairs.filter { $0.mode == mode }.count * 2
                            Text(count.formatted()).caption().monospacedDigit()
                                .accessibilityLabel("\(count) sentences").help("\(count) sentences")
                        }
                        Image(systemName: "chevron.right")
                    }.lineLimit(1).padding(.horizontal, 14).frame(height: 44).contentShape(Rectangle())
                }.buttonStyle(QuietButton())
                    .help(
                        sample
                            ?? (mode == .adaptive
                                ? "Based on misses, edits and timing" : "Mix all four collections"))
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
                    Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(ink)
                    Text(text).caption().lineLimit(1)
                }
                Spacer()
                Text("\(text.split(separator:" ").count) words").caption().fixedSize()
                Image(systemName: "chevron.right").foregroundColor(muted)
            }.padding(.horizontal, 14).padding(.vertical, 9).contentShape(Rectangle())
        }.buttonStyle(QuietButton()).help(text)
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
            Label(
                "\(delta > 0 ? "+" : "")\(delta) WPM vs. last run",
                systemImage: delta == 0 ? "equal" : delta > 0 ? "arrow.up.right" : "arrow.down.right"
            )
            .caption().help("Previous run: \(baseline) WPM")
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
                metric("Word accuracy", stats.accuracy(false)).help(
                    "Share of labeled words matching their targets.")
                let keys = stats.keyScore
                metric("Key accuracy", keys.label).help(keys.help).accessibilityHint(keys.help)
            } else {
                metric("Words", String(stats.trials.count))
            }
        }
        HStack(spacing: 18) {
            if !stats.guided.isEmpty {
                Text("Raw WPM  \(stats.rawWPM)").help("All accepted words, including misses.")
            }
            Label(stats.elapsed, systemImage: "timer").help("Active typing time, excluding pauses.")
            Label("\(stats.trials.reduce(0){$0+$1.saved}) keys saved", systemImage: "keyboard")
        }.caption().monospacedDigit()
        if stats.wpm != "—" {
            SpeedChart(samples: stats.speeds, session: session) { trial in m.selected = trial }
        }
        if !stats.guided.isEmpty {
            HStack(spacing: 10) {
                let hits = stats.guided.filter { $0.finalHit == true }.count
                Label("\(hits) / \(stats.guided.count)", systemImage: "checkmark")
                    .help("Words matched").accessibilityLabel("\(hits) of \(stats.guided.count) words matched")
                Text("·")
                Text("First guess  \(stats.accuracy(true))")
                Spacer()
                let tricky = stats.misses.prefix(5)
                if !tricky.isEmpty {
                    Button(tricky.count == 1 ? "Practice 1 word" : "Practice \(tricky.count) words") {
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
        AttemptList(m: m, results: stats, session: session).id(session ? nil : stats.trials.first?.id)
    }
    func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).caption().lineLimit(1)
            Text(value).font(.system(size: 26, weight: .medium)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 2)
    }
}
private struct HandDiagram: View {
    let hand: TypingHand
    var body: some View {
        VStack(spacing: 2) {
            ForEach(0..<3) { row in
                HStack(spacing: 2) {
                    ForEach(0..<10) { column in
                        RoundedRectangle(cornerRadius: 1)
                            .fill((column < 5) == (hand == .left) ? muted : keyRim)
                            .frame(width: 5, height: 5)
                    }
                }.offset(x: CGFloat(row - 1) * 2)
            }
        }.padding(.horizontal, 2)
    }
}

struct Preferences: View {
    @ObservedObject var m: LabModel
    private func choice<Value: SettingOption, Preview: View>(
        _ title: String, _ selection: Binding<Value>, @ViewBuilder preview: () -> Preview
    ) -> some View {
        let hint = selection.wrappedValue.explanation
        return HStack(spacing: 22) {
            Text(title).font(.system(size: 14, weight: .medium)).fixedSize()
            Spacer(minLength: 0)
            preview().font(.system(size: 13)).foregroundStyle(muted)
                .lineLimit(1).accessibilityHidden(true).settingsTarget("example-" + title)
            choiceMenu(title, selection).accessibilityHint(hint)
        }.frame(minHeight: 30).help(hint)
    }
    private func example(_ input: String, _ output: String, enabled: Bool) -> some View {
        HStack(spacing: 8) {
            if enabled {
                Text(input)
                Image(systemName: "arrow.right").font(.system(size: 10))
                Text(output).foregroundStyle(ink)
            }
        }
    }
    var body: some View {
        let hand = m.settings.typingHand
        VStack(alignment: .leading, spacing: 9) {
            choice(
                "Appearance",
                Binding(get: { m.settings.appearance ?? .system }, set: { m.settings.appearance = $0 })
            ) {
                Image(
                    systemName: m.settings.appearance == .dark
                        ? "moon.fill" : m.settings.appearance == .light ? "sun.max" : "circle.lefthalf.filled")
            }
            Divider()
            choice("Typing hand", Binding(get: { hand }, set: { m.settings.hand = $0 })) {
                HandDiagram(hand: hand)
            }
            Divider()
            choice("Corrections", $m.settings.correction) {
                example(
                    Composer.keys(for: "hello", hand: hand), "hello",
                    enabled: m.settings.correction != .disabled)
            }
            Divider()
            choice("Next words", $m.settings.prediction) {
                HStack(spacing: 4) {
                    if m.settings.prediction != .off {
                        Text("thank").foregroundStyle(ink)
                        Text("you")
                    }
                }
            }
            Divider()
            choice("Suggestion panel", $m.settings.panels) {
                HStack(spacing: 9) {
                    if m.settings.panels == .manual {
                        ShortcutKey(m.settings.useThumb ? hand.rawValue + " ⌘" : "⌥ ↓")
                    } else {
                        Text("would").foregroundStyle(ink).fontWeight(.medium)
                        Text("world")
                        if m.settings.panels == .full { Image(systemName: "ellipsis") }
                    }
                }
            }
        }
        Text("Word corrections").font(.headline).padding(.top, 6)
        VStack(alignment: .leading, spacing: 9) {
            choice("Caps", $m.settings.caps) {
                example("i", "I", enabled: m.settings.caps != .off)
            }
            Divider()
            choice("Punctuation", $m.settings.punctuation) {
                if m.settings.punctuation == .strong {
                    example("Are you sure.", "Are you sure?", enabled: true)
                } else {
                    example("dont", "don’t", enabled: m.settings.punctuation != .off)
                }
            }
            Divider()
            choice("Typos", $m.settings.typos) {
                example("wrod", "word", enabled: m.settings.typos != .off)
            }
        }
        Text("Learning").font(.headline).padding(.top, 6)
        LearningSettings(m: m)
        Text("Shortcuts").font(.headline).padding(.top, 6)
        VStack(alignment: .leading, spacing: 9) {
            toggle(
                "Cycle choices or accept next word", "Reveal choices, cycle or accept a gray next word.",
                $m.settings.useThumb, keys: hand.rawValue + " ⌘")
            Divider()
            toggle(
                "Numbers and symbols", "Tap for numbers and punctuation. Tap Shift for more symbols.",
                Binding(get: { m.settings.symbolShortcut != false }, set: { m.settings.symbolShortcut = $0 }),
                keys: hand.rawValue + " ⌥")
            Divider()
            toggle(
                "Cycle previous word", "Cycle the previous word for two seconds.", $m.settings.cycleSpace,
                keys: "Space ×2")
            Divider()
            toggle(
                "Capitalize or undo", "Tap to change the first letter’s case. Tap after Space to undo.",
                $m.settings.undoShift, keys: hand.rawValue + " ⇧")
        }.padding(.bottom, 8)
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
func toggle(_ title: String, _ detail: String, _ binding: Binding<Bool>, keys: String? = nil) -> some View {
    row(title, "") {
        if let keys { ShortcutKey(keys).accessibilityHidden(true) }
        Toggle(title, isOn: binding).toggleStyle(.switch).labelsHidden().controlSize(.small)
            .accessibilityLabel([title, keys].compactMap { $0 }.joined(separator: ", "))
            .accessibilityHint(detail).settingsTarget("switch-" + title)
    }.frame(minHeight: 30).help(detail)
}
struct DictionaryView: View {
    @ObservedObject var m: LabModel
    @FocusState private var focused: Bool
    @State private var selection: TextSelection?

    // Show the final word of the current phrase using this hand's actual mapping.
    static func preview(_ text: String, at cursor: String.Index?) -> String? {
        let line: Substring
        if let cursor, cursor <= text.endIndex, let position = cursor.samePosition(in: text) {
            let start =
                text[..<position].lastIndex(where: \.isNewline).map { text.index(after: $0) } ?? text.startIndex
            line = text[start...].prefix { !$0.isNewline }
        } else {
            line = text.split(whereSeparator: \.isNewline).last ?? ""
        }
        guard let word = line.split(whereSeparator: { !$0.isLetter }).last,
            word.count <= 48, word.allSatisfy(\.isASCII)
        else { return nil }
        return String(word)
    }
    private var cursor: String.Index? {
        if case .selection(let range) = selection?.indices { return range.lowerBound }
        return nil
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("Words and phrases").font(.headline)
                Text("One per line").caption()
                Spacer()
                Text("\(m.vocabulary.count.formatted()) / 20,000").font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(m.vocabulary.count > 20000 ? coral : muted)
            }
            TextEditor(text: $m.vocabulary, selection: $selection).font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .overlay(alignment: .topLeading) {
                    if m.vocabulary.isEmpty {
                        Text("Zerkalo\nRed Ducks\nDeploy to Vercel").font(.system(size: 14))
                            .foregroundStyle(muted).padding(.leading, 5).allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityHint("One per line. Use a phrase to prefer its last word in context.")
                .help("Use a phrase to prefer its last word in context.")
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
                Label(
                    m.dirty ? "Unsaved changes" : "Saved on this Mac",
                    systemImage: m.dirty ? "pencil" : "lock"
                ).caption().help("FoldPractice/writing.txt")
                Spacer()
                Button(m.dirty ? "Discard edits" : "Reload") { m.loadWords() }.buttonStyle(Action())
                Button("Save changes") { m.saveWords() }.buttonStyle(Action(primary: true))
                    .disabled(!m.dirty || m.vocabulary.count > 20000).settingsTarget("dictionary-save")
            }
            if let word = Self.preview(m.vocabulary, at: cursor) {
                Divider()
                HStack(spacing: 12) {
                    HandDiagram(hand: m.settings.typingHand).accessibilityHidden(true)
                    KeySequence(
                        keys: Composer.keys(for: word.lowercased(), hand: m.settings.typingHand), progress: 0)
                    Image(systemName: "arrow.right").caption()
                    Text(word).fontWeight(.medium).lineLimit(1)
                }.help("Keys for the last word on this line").settingsTarget("dictionary-preview")
            }
        }.padding(.vertical, 8)
    }
}
struct LearningSettings: View {
    @ObservedObject var m: LabModel
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            toggle(
                "Learn from Practice", "Learn from Guided tests and choices in Free typing.",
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
                "Learned assistance",
                m.settings.useLearnedCorrections
                    ? "Apply your patterns with Balanced or Bold corrections."
                    : "Your patterns stay saved. Typing uses the base model.",
                $m.settings.useLearnedCorrections)
            Divider()
            row("Learned patterns", "") {
                Button("Preview…") { m.previewProfile() }.buttonStyle(Action()).settingsTarget(
                    "profile-preview")
            }
            if m.settings.practiceCounts?.isEmpty == false || m.settings.practiceProfiles?.isEmpty == false
                || m.settings.rules.contains(where: { $0.feedbackID != nil })
            {
                Divider()
                row("Reset learning", "") {
                    Button("Reset…") { confirm = true }.buttonStyle(Action()).settingsTarget("reset-open")
                }
            }
        }
        .sheet(isPresented: $confirm) { ResetLearningDialog(m: m) }
    }
}
struct ResetLearningDialog: View {
    @ObservedObject var m: LabModel
    @State private var confirmation = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Reset learning for both hands?").font(.system(size: 16, weight: .semibold))
            Text(
                "This permanently deletes your learned patterns and word choice counts, including all app learning sessions. You can’t undo it."
            )
            .fixedSize(horizontal: false, vertical: true)
            Text(
                "Your dictionary, saved History and keyboard settings stay intact. Past tests won’t train your profile again."
            ).caption().fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 7) {
                Text("Type **RESET** to confirm.")
                TextField("", text: $confirmation)
                    .textFieldStyle(.plain).mono(14).focused($focused)
                    .accessibilityLabel("Type RESET to confirm")
                    .padding(.horizontal, 10).frame(height: 34)
                    .background(plate, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(focused ? muted : line))
                    .settingsTarget("reset-field")
            }
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(Action())
                    .settingsTarget("reset-cancel")
                Button("Reset learning", role: .destructive) {
                    guard confirmation == "RESET" else { return }
                    m.forgetCorrections()
                    dismiss()
                }.buttonStyle(.borderedProminent).tint(.red)
                    .disabled(confirmation != "RESET").settingsTarget("reset-confirm")
            }.padding(.top, 4)
        }.font(.system(size: 13)).foregroundStyle(ink).padding(22).frame(width: 412).background(canvas)
            .onAppear { focused = true }
    }
}
struct Rules: View {
    @ObservedObject var m: LabModel
    @State private var editing: AppRule?
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button {
                    m.page = .typing
                } label: {
                    HStack(spacing: 6) {
                        Text("Typing defaults")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }.padding(.horizontal, 4)
                }.buttonStyle(QuietButton())
                Spacer()
                Button("Add app…") { m.addApp() }.buttonStyle(Action(primary: true)).settingsTarget("add-app")
            }
            if m.settings.rules.isEmpty {
                Text("All apps use your typing defaults.").caption().frame(maxWidth: .infinity).padding(
                    .vertical, 48)
            } else {
                HStack(spacing: 16) {
                    Text("Application").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Learn for 24h").frame(width: 110)
                    Text("Sessions").frame(width: 132, alignment: .trailing).padding(.trailing, 3)
                }.caption().padding(.top, 10)
                VStack(spacing: 0) {
                    ForEach($m.settings.rules) { $rule in
                        Divider()
                        HStack(spacing: 16) {
                            Button {
                                editing = rule
                            } label: {
                                HStack(spacing: 10) {
                                    AppIcon(bundleID: rule.id, size: 32)
                                    Text(rule.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(
                                        ink
                                    )
                                    .lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 6)
                                    Text(
                                        rule.correction == .disabled
                                            ? "Off" : rule.overrides == TypingOverrides() ? "Default" : "Custom"
                                    ).caption().fixedSize()
                                    Image(systemName: "chevron.right").font(
                                        .system(size: 10, weight: .semibold))
                                }.padding(.horizontal, 4).contentShape(Rectangle())
                            }.buttonStyle(QuietButton()).help("Edit " + rule.name + " settings")
                                .accessibilityLabel("Edit " + rule.name + " settings").settingsTarget(
                                    "edit-" + rule.id)
                            AppFeedbackControls(rule: $rule, model: m)
                        }.frame(height: 56)
                    }
                    Divider()
                }
            }
        }.padding(.vertical, 8)
            .sheet(item: $editing) { app in
                RuleEditor(
                    m: m,
                    rule: Binding(
                        get: { m.settings.rules.first(where: { $0.id == app.id }) ?? app },
                        set: { updated in
                            if let index = m.settings.rules.firstIndex(where: { $0.id == app.id }) {
                                m.settings.rules[index] = updated
                            }
                        }))
            }
    }
}

struct RuleEditor: View {
    @ObservedObject var m: LabModel
    @Binding var rule: AppRule
    @Environment(\.dismiss) private var dismiss
    @State private var removing = false
    private var local: TypingOverrides { rule.overrides ?? TypingOverrides() }
    private func binding<T>(_ path: WritableKeyPath<TypingOverrides, T?>) -> Binding<T?> {
        Binding(
            get: { local[keyPath: path] },
            set: { value in
                var updated = local
                updated[keyPath: path] = value
                rule.overrides = updated
            })
    }
    private func field<T: Hashable>(
        _ name: String, _ path: WritableKeyPath<TypingOverrides, T?>, default fallback: T, choices: [T],
        label: @escaping (T) -> String
    ) -> some View {
        let value = binding(path)
        let inherited = "Default · " + label(fallback)
        let custom = value.wrappedValue != nil
        let shown = label(value.wrappedValue ?? fallback)
        return HStack {
            Text(name)
            Spacer()
            if custom {
                Button {
                    value.wrappedValue = nil
                } label: {
                    Image(systemName: "arrow.uturn.backward").frame(width: 24, height: 24)
                }.buttonStyle(QuietButton()).help("Restore " + label(fallback))
                    .accessibilityLabel("Restore default for " + name)
                    .settingsTarget("restore-" + name)
            }
            Menu {
                Picker(name, selection: value) {
                    Text(inherited).tag(Optional<T>.none)
                    Divider()
                    ForEach(choices, id: \.self) { option in Text(label(option)).tag(Optional(option)) }
                }.pickerStyle(.inline)
            } label: {
                FieldLabel(value: shown, width: 165, inherited: !custom)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .accessibilityLabel(name).accessibilityValue(custom ? shown : inherited)
            .help(custom ? "App setting" : "Uses your Typing default")
            .settingsTarget("override-" + name)
        }
    }
    private func option<T: SettingOption>(
        _ name: String, _ path: WritableKeyPath<TypingOverrides, T?>, _ fallback: T
    ) -> some View {
        field(name, path, default: fallback, choices: Array(T.allCases), label: { $0.rawValue })
    }
    private func flag(_ name: String, _ path: WritableKeyPath<TypingOverrides, Bool?>, _ fallback: Bool)
        -> some View
    {
        field(name, path, default: fallback, choices: [true, false], label: { $0 ? "On" : "Off" })
    }
    private func remove() {
        let id = rule.id
        dismiss()
        m.settings.rules.removeAll { $0.id == id }
    }
    var body: some View {
        let defaults = m.settings
        let hand = (local.hand ?? defaults.typingHand).rawValue
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AppIcon(bundleID: rule.id, size: 36)
                Text(rule.name).font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Use defaults") { rule.overrides = TypingOverrides() }
                    .buttonStyle(QuietButton()).disabled(local == TypingOverrides()).settingsTarget(
                        "rule-defaults")
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    option("Corrections", \.correction, defaults.correction)
                    Group {
                        option("Next words", \.prediction, defaults.prediction)
                        option("Suggestion panel", \.panels, defaults.panels)
                        option("Typing hand", \.hand, defaults.typingHand)
                        option("Caps", \.capsLevel, defaults.caps)
                        option("Punctuation", \.punctuationLevel, defaults.punctuation)
                        option("Typos", \.typoLevel, defaults.typos)
                        flag("Learned assistance", \.learnedAssistance, defaults.useLearnedCorrections)
                        Divider().padding(.vertical, 3)
                        Text("Shortcuts").caption()
                        flag(hand + " Command", \.useThumb, defaults.useThumb)
                        flag(hand + " Option", \.symbolShortcut, defaults.symbolShortcut != false)
                        flag(hand + " Shift", \.undoShift, defaults.undoShift)
                        flag("Double Space", \.cycleSpace, defaults.cycleSpace)
                    }.disabled(rule.correction == .disabled).opacity(rule.correction == .disabled ? 0.45 : 1)
                }.padding(.vertical, 2).padding(.trailing, 3)
            }.frame(height: 414)
            Divider()
            HStack {
                Button("Remove app…") { removing = true }.buttonStyle(QuietButton())
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(Action(primary: true)).keyboardShortcut(.defaultAction)
                    .settingsTarget("rule-done")
            }
        }.font(.system(size: 13, weight: .medium)).foregroundStyle(ink).padding(20).frame(width: 460)
            .background(canvas)
            .alert("Remove " + rule.name + "?", isPresented: $removing) {
                Button("Remove app", role: .destructive) { remove() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes this app’s learning sessions and restores your typing defaults.")
            }
    }
}
