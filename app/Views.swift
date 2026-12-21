import SwiftUI
import Cocoa

// Dynamic NSColors follow the window and sheets as macOS changes appearance.
func paired(_ light: Int, _ dark: Int) -> Color {
    Color(
        nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
}
let shell = paired(0xf2f2f3, 0x0a0a0b)
let canvas = paired(0xffffff, 0x121214)
let plate = paired(0xf9f9fa, 0x1b1b1d)
let line = paired(0xe5e5e7, 0x2a2a2e)
let muted = paired(0x65656c, 0xa4a4aa)
let ink = paired(0x242428, 0xededf0)
let activeFill = paired(0xe3e3e6, 0x252527)
let softFill = paired(0xededf0, 0x29292c)
let keySurface = paired(0xffffff, 0x29292c)
let keyRim = paired(0xdcdce0, 0x39393e)
let keyShadow = paired(0xcbcbd0, 0x0c0c0d)
let mint = paired(0x005d3b, 0x96d9b1)
let coral = paired(0xad2718, 0xff9d96)
extension View {
    @ViewBuilder func practiceTarget(_ name: String) -> some View {
        #if LAB_TEST
            onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { practiceFrames[name] = $0 }
        #else
            self
        #endif
    }
    @ViewBuilder func settingsTarget(_ name: String) -> some View {
        #if SETTINGS_TEST
            practiceTarget(name)
        #else
            self
        #endif
    }
    func caption() -> some View { font(.system(size: 12)).foregroundColor(muted) }
    func mono(_ size: CGFloat = 13) -> some View {
        font(.system(size: size, weight: .medium, design: .monospaced))
    }
}
struct Action: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12.5, weight: .semibold))
            .padding(.horizontal, 12).frame(height: 28)
            .foregroundColor(primary ? canvas : ink)
            .background(primary ? ink : softFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.46 : configuration.isPressed ? 0.72 : 1)
    }
}
struct FieldMenu<Content: View>: View {
    let title: String
    let value: String
    var width: CGFloat = 165
    @ViewBuilder var content: () -> Content
    var body: some View {
        Menu(content: content) {
            HStack(spacing: 8) {
                Text(value).font(.system(size: 13, weight: .medium)).foregroundStyle(ink).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(muted)
            }.padding(.horizontal, 10).frame(width: width, height: 28)
                .background(softFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .accessibilityLabel(title).accessibilityValue(value)
            .settingsTarget("menu-" + title)
    }
}
func choiceMenu<Value>(_ title: String, _ selection: Binding<Value>) -> some View
where Value: CaseIterable & RawRepresentable & Hashable, Value.RawValue == String {
    FieldMenu(title: title, value: selection.wrappedValue.rawValue) {
        Picker(title, selection: selection) {
            ForEach(Array(Value.allCases), id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.inline).labelsHidden()
    }
}
// Remove the outgoing page immediately. Only the incoming content animates,
// so the old passage never shows through a chart or a settings form.
private struct PageEntrance: ViewModifier {
    let enabled: Bool
    @State private var visible = false
    func body(content: Content) -> some View {
        content.opacity(visible || !enabled ? 1 : 0.7)
            .offset(y: visible || !enabled ? 0 : 4)
            .onAppear { withAnimation(enabled ? .easeOut(duration: 0.14) : nil) { visible = true } }
    }
}

struct RootView: View {
    @ObservedObject var m: LabModel
    @State var clearing = false
    @State private var showSaving = false
    @State private var sidebar = true
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                tool("sidebar.left", "Toggle sidebar") {
                    withAnimation(reduced ? nil : .easeInOut(duration: 0.18)) { sidebar.toggle() }
                }
                tool("chevron.left", "Back") { m.back() }.disabled(!m.canGoBack)
                tool("chevron.right", "Forward") { m.forward() }.disabled(m.future.isEmpty)
                if !sidebar { tool("magnifyingglass", "Search   ⌘K") { m.openSearch() } }
                Spacer()
            }.buttonStyle(.plain).foregroundStyle(muted).font(.system(size: 13, weight: .medium))
                .padding(.leading, 94).frame(height: 42)
            HStack(spacing: 0) {
                if sidebar {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            Image(nsImage: NSImage(named: "ZerkaloTemplate") ?? NSApp.applicationIconImage)
                                .renderingMode(.template).resizable().interpolation(.high)
                                .scaledToFit().frame(width: 28, height: 28).foregroundStyle(ink)
                            Text("Zerkalo").font(.system(size: 14, weight: .semibold))
                            Spacer()
                            tool("magnifyingglass", "Search   ⌘K") { m.openSearch() }
                                .buttonStyle(.plain).foregroundStyle(muted)
                        }.frame(height: 43).padding(.horizontal, 7).padding(.bottom, 18)
                        nav("Keyboard", Page.keyboardPages)
                        Spacer().frame(height: 24)
                        nav("Lab", Page.labPages)
                        Spacer()
                    }.padding(.horizontal, 11).frame(width: 204)
                }
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Text(m.page.rawValue).font(.system(size: 14, weight: .semibold)).transaction {
                            $0.animation = nil
                        }
                        Spacer()
                        if m.page == .practice && !m.exercise.isEmpty {
                            Button {
                                showSaving.toggle()
                            } label: {
                                Label(
                                    m.saveTests ? "Saving to History" : "Saving off",
                                    systemImage: m.saveTests ? "clock.badge.checkmark" : "clock"
                                )
                                .padding(.horizontal, 7).fixedSize()
                            }.buttonStyle(QuietButton()).popover(isPresented: $showSaving) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Toggle("Save completed tests", isOn: $m.saveTests)
                                        .toggleStyle(.switch).controlSize(.small)
                                    Text(
                                        "Keep guided keys, timings and suggestions on this Mac. Free typing stays out of History."
                                    )
                                    .caption().fixedSize(horizontal: false, vertical: true)
                                }.frame(width: 252).padding(16)
                            }
                        }
                        if m.page == .practice {
                            Button {
                                m.page = .exercises
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "list.bullet")
                                    Text("Exercises")
                                }.padding(.horizontal, 8).fixedSize()
                            }.buttonStyle(QuietButton())
                        }
                        if m.page == .results && (!m.trials.isEmpty || !m.steps.isEmpty) {
                            if m.exported != nil {
                                Button("Show file") {
                                    if let url = m.exported {
                                        NSWorkspace.shared.activateFileViewerSelecting([url])
                                    }
                                }.buttonStyle(.plain).caption()
                            }
                            if !m.showingTest || m.trials.count >= 500 {
                                Button("New session") {
                                    m.pause(); clearing = true
                                }
                                .buttonStyle(QuietButton()).help(
                                    "Clear the current session and return to Practice")
                            }
                            Button {
                                m.export()
                            } label: {
                                Label("Export", systemImage: "square.and.arrow.up")
                            }
                            .help(m.showingTest ? "Save this test as JSON" : "Save the full session as JSON")
                            .buttonStyle(Action())
                        }
                        if m.page == .archive {
                            if let url = m.savedDetail?.item.url {
                                Button("Show file") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                    .buttonStyle(QuietButton())
                            } else {
                                Button {
                                    m.showReports()
                                } label: {
                                    Label("Open folder", systemImage: "folder").fixedSize().padding(
                                        .horizontal, 6)
                                }.buttonStyle(QuietButton())
                            }
                        }
                    }.padding(.horizontal, 18).frame(height: 46)
                    Divider()
                    ZStack {
                        if m.page == .practice {
                            LabView(m: m).padding(.horizontal, 18).padding(.vertical, 10)
                        } else {
                            ScrollViewReader { reader in
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 16) {
                                        switch m.page {
                                        case .practice: EmptyView()
                                        case .exercises: Exercises(m: m)
                                        case .results: ResultsView(m: m)
                                        case .archive: ArchivePage(m: m)
                                        case .typing: Preferences(m: m)
                                        case .words: DictionaryView(m: m)
                                        case .rules: Rules(m: m)
                                        }
                                    }.frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
                                        .padding(.horizontal, 18).padding(.vertical, 32).id("content")
                                        .environment(\.listScroll, reader)
                                }
                                .onChange(of: m.savedDetail?.item.id) { _, _ in
                                    reader.scrollTo("content", anchor: .top)
                                }
                            }
                        }
                    }.background(canvas).modifier(PageEntrance(enabled: !reduced && !m.showingTest))
                        .id(m.page).transition(.identity)
                }.background(canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(line))
                    .shadow(color: .black.opacity(0.045), radius: 2, y: 1)
            }.padding(.leading, sidebar ? 0 : 8).padding(.trailing, 8)
            HStack(spacing: 7) {
                Spacer()
                Button(action: m.openSetup) {
                    HStack(spacing: 7) {
                        Circle().fill(m.keyboard == .active ? mint : muted).frame(width: 6, height: 6)
                        Text(m.keyboard.label)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                    }.frame(height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Keyboard setup")
            }.caption().frame(height: 32).padding(.trailing, 19)
        }.background(shell).foregroundStyle(ink).tint(ink)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
                _ in m.updateSource()
            }
            .sheet(isPresented: $m.showingSetup, onDismiss: m.closeSetup) {
                if let lesson = m.welcome {
                    WelcomeView(m: m, lesson: lesson)
                } else {
                    SetupView(m: m)
                }
            }
            .sheet(isPresented: $m.searching) { Search(m: m) }
            .onChange(of: m.settings) { _, _ in m.saveSettings() }
            .onChange(of: m.settings.learn) { _, _ in m.refreshPractice() }
            .onChange(of: m.saveTests) { _, save in
                m.refreshPractice()
                if !CommandLine.arguments.contains("--lab-test") {
                    UserDefaults.standard.set(save, forKey: "saveCompletedTests")
                }
            }
            .sheet(
                item: $m.selected,
                onDismiss: {
                    if let drill = m.replayDrill { m.replayDrill = nil; m.requestLesson(drill.text) }
                }
            ) { trial in
                TraceView(trial: trial, practice: { m.replayDrill = $0 }) { word in
                    m.setTarget(word, for: trial.id)
                }
            }
            .alert("Clear this session?", isPresented: $clearing) {
                Button("Cancel", role: .cancel) {}
                Button("New session", role: .destructive) { m.reset() }
            } message: {
                Text(
                    "This removes the current practice session. Saved History, exported files and keyboard settings stay intact."
                )
            }
            .alert(
                m.exercise.isEmpty ? "Discard this word?" : "Leave this test?",
                isPresented: Binding(
                    get: { m.pendingLesson != nil }, set: { if !$0 { m.pendingLesson = nil } }),
                presenting: m.pendingLesson
            ) { text in
                Button("Cancel", role: .cancel) {}
                Button(m.exercise.isEmpty ? "Discard word" : "Leave test", role: .destructive) {
                    m.select(text)
                }
            } message: { _ in
                Text("You’ll lose your place and any unfinished word. Completed attempts stay in Results.")
            }
            .alert("Zerkalo", isPresented: Binding(get: { m.issue != nil }, set: { if !$0 { m.issue = nil } }))
        {
            Button("OK") { m.issue = nil }
        } message: {
            Text(m.issue ?? "")
        }
    }
    func tool(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 30, height: 30).contentShape(Rectangle()).modifier(
                HoverFill(pressed: false))
        }
        .help(label).accessibilityLabel(label)
    }
    func nav(_ section: String, _ pages: [Page]) -> some View {
        Group {
            Text(section).font(.system(size: 12, weight: .medium)).foregroundStyle(muted).padding(.leading, 10)
                .padding(.bottom, 6)
            ForEach(pages, id: \.self) { page in NavLink(m: m, page: page, selection: selection) }
        }
    }
}

struct LabView: View {
    @ObservedObject var m: LabModel
    @State private var hovering = false
    @State private var copied = false
    @Environment(\.accessibilityReduceMotion) var reduced
    @Namespace private var modes
    var action: String {
        m.running
            ? "Pause"
            : m.done ? "Try again" : m.started ? "Resume" : m.exercise.isEmpty ? "Start" : "Start test"
    }
    var body: some View {
        GeometryReader { bounds in
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    mode("Guided", guided: true)
                    mode("Free typing", guided: false)
                    Spacer()
                    if !m.exercise.isEmpty {
                        FieldMenu(title: "Collection", value: m.collection?.rawValue ?? "Collection") {
                            ForEach(CollectionMode.allCases, id: \.self) { mode in
                                Button {
                                    m.newPassage(mode)
                                } label: {
                                    Label(
                                        mode.rawValue,
                                        systemImage: mode == m.collection ? "checkmark" : mode.icon)
                                }
                            }
                        }
                        FieldMenu(
                            title: "Passage length",
                            value: m.collection == nil ? "Length" : lengthLabel(m.deck.length), width: 128
                        ) {
                            ForEach(PracticeDeck.lengths, id: \.self) { n in
                                Button {
                                    m.newPassage(length: n)
                                } label: {
                                    if n == m.deck.length && m.collection != nil {
                                        Label(lengthLabel(n), systemImage: "checkmark")
                                    } else {
                                        Text(lengthLabel(n))
                                    }
                                }
                            }
                        }.help("Choose a new passage length")
                        Button {
                            m.newPassage()
                        } label: {
                            Image(systemName: "arrow.right.to.line").frame(width: 30)
                        }.buttonStyle(QuietButton()).help("Next passage").accessibilityLabel("Next passage")
                    } else {
                        Button {
                            m.tapKey("⌥")
                        } label: {
                            Text(
                                (m.settings.symbolShortcut != false ? "⌥  " : "")
                                    + (m.pad == nil ? "123" : "ABC")
                            ).fixedSize()
                        }.buttonStyle(Action(primary: m.pad != nil))
                            .help(m.pad == nil ? "Numbers and punctuation" : "Return to letters")
                            .accessibilityLabel(m.pad == nil ? "Numbers and punctuation" : "Return to letters")
                    }
                    Button {
                        m.expanded.toggle()
                    } label: {
                        Image(
                            systemName: m.expanded
                                ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
                        ).frame(width: 32, height: 30)
                    }.buttonStyle(QuietButton()).help(m.expanded ? "Show keyboard" : "Expand passage")
                        .accessibilityLabel(m.expanded ? "Show keyboard" : "Expand passage").disabled(
                            m.pad != nil)
                }.font(.system(size: 12.5, weight: .medium))
                    .frame(maxWidth: m.expanded ? 980 : 760).padding(.horizontal, 24)
                Spacer(minLength: 2)
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        if m.done {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(mint)
                            Text(
                                "\(m.currentTrials.filter{$0.finalHit==true}.count) of \(m.words.count) matched"
                            )
                            Button("Edit last word") { m.editLastWord() }.buttonStyle(QuietButton())
                        } else if let target = m.target {
                            Text(target).font(.system(size: 16, weight: .medium)).lineLimit(1)
                            KeySequence(keys: m.keyHint, progress: m.matchedKeys)
                        } else {
                            Text("\(m.position) \(m.position==1 ? "word":"words")").monospacedDigit()
                                .foregroundStyle(muted)
                            let n = m.freeCorrections
                            Button {
                                m.page = .words
                            } label: {
                                HStack(spacing: 6) {
                                    Image(
                                        systemName: m.settings.learn
                                            ? (n > 0 ? "checkmark.circle" : "brain") : "pause.circle"
                                    )
                                    .foregroundStyle(m.settings.learn && n > 0 ? mint : muted)
                                    Text(
                                        !m.settings.learn
                                            ? "Learning off"
                                            : n == 0
                                                ? "Learning from corrections"
                                                : "\(n) \(n==1 ? "correction":"corrections") counted")
                                }.font(.system(size: 12)).padding(.horizontal, 6)
                            }.buttonStyle(QuietButton())
                                .help(
                                    "Choose a suggestion or set a target under Review word. Review learned patterns in Dictionary."
                                )
                        }
                        Spacer(minLength: 0)
                        if m.position > 0 || m.hasDraft {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(m.currentText, forType: .string)
                                copied = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
                            } label: {
                                Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 30)
                            }
                            .buttonStyle(QuietButton()).help("Copy text").accessibilityLabel("Copy text")
                        }
                        if m.running && m.lastDraft {
                            Button("Finish ↩") { m.press("Return", source: "button") }.buttonStyle(
                                Action(primary: true))
                        }
                        Button {
                            if m.running { m.pause() } else { m.focusPractice() }
                        } label: {
                            HStack(spacing: 7) {
                                Image(
                                    systemName: m.running
                                        ? "pause.fill" : m.done ? "arrow.clockwise" : "play.fill"
                                ).font(.system(size: 11))
                                Text(action)
                            }.fixedSize().frame(width: 82)
                        }.buttonStyle(Action(primary: !m.running)).keyboardShortcut(
                            .return, modifiers: .command
                        )
                        .help("\(action)   ⌘↩").practiceTarget("action")
                    }.lineLimit(1).frame(height: 32)
                    let large = m.expanded && m.pad == nil
                    entry.frame(
                        height: max(126, min(large ? 650 : 170, bounds.size.height - (large ? 225 : 386)))
                    )
                    .practiceTarget("entry").padding(.top, 12)
                    Color.clear.frame(height: 54).overlay { Inspector(m: m) }
                    if !large {
                        KeyGuide(m: m).frame(width: 356).practiceTarget("keyboard").transition(.opacity)
                    }
                    shortcuts.frame(height: 24).padding(.top, 14)
                }.frame(maxWidth: m.expanded ? 980 : 760).padding(.horizontal, 24)
                Spacer(minLength: 2)
                review.frame(maxWidth: m.expanded ? 980 : 760).padding(.horizontal, 24).frame(height: 32)
            }.frame(width: bounds.size.width, height: bounds.size.height)
                .animation(reduced ? nil : .easeInOut(duration: 0.19), value: m.expanded)
        }
    }
    var entry: some View {
        VStack(spacing: 0) {
            PassageView(passage: Passage(m)) { m.focusPractice() }
                .padding(.top, 5)
            HStack(spacing: 8) {
                if !m.hint.isEmpty {
                    Text(m.hint).foregroundStyle(ink)
                } else if m.done {
                    Text("Click to try again")
                } else if m.running, let index = m.alternativeTarget {
                    let shortcut = m.settings.useThumb ? m.settings.typingHand.rawValue + " ⌘" : "⌥ ↓"
                    let target = m.composer.formatted(m.composer.readings[index])
                    Text("Use \(shortcut) to select “\(target)”, then Space to accept")
                } else if m.running {
                    Circle().fill(mint).frame(width: 6, height: 6)
                    if m.hasDraft { Text(m.draftKeys).mono(12).truncationMode(.head) } else { Text("Typing") }
                    if let correction = m.keyCorrection { Text(correction).foregroundStyle(coral) }
                } else if m.started {
                    Label("Paused · Click to resume", systemImage: "pause.circle")
                } else {
                    Label(
                        m.exercise.isEmpty ? "On this Mac only" : "Click to start",
                        systemImage: m.exercise.isEmpty ? "lock" : "cursorarrow.click"
                    )
                    .help("Only practice keys in this window are recorded.")
                }
                Spacer()
                if !m.words.isEmpty {
                    ProgressView(value: Double(m.position), total: Double(m.words.count))
                        .progressViewStyle(.linear).controlSize(.mini).frame(width: 65)
                        .animation(reduced ? nil : .easeOut(duration: 0.15), value: m.position)
                        .accessibilityLabel("Exercise progress")
                    Text("\(m.position) / \(m.words.count)").monospacedDigit()
                }
            }.caption().lineLimit(1).padding(.horizontal, 17).frame(height: 34)
                .contentShape(Rectangle()).onTapGesture { m.focusPractice() }
        }.background(plate, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12).strokeBorder(m.running ? muted : hovering ? keyRim : line)
                    .allowsHitTesting(false)
            )
            .onHover { hovering = $0 }
            .animation(reduced ? nil : .easeOut(duration: 0.12), value: hovering)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Practice passage")
            .accessibilityAction(named: Text(m.done ? "Try again" : "Focus passage")) { m.focusPractice() }
    }
    var shortcuts: some View {
        HStack(spacing: 19) {
            if let pad = m.pad {
                shortcut(m.settings.typingHand.rawValue + " ⇧", pad.nextTitle)
                shortcut("Space", "Add space")
                shortcut("Esc", "Letters")
            } else if m.done {
                shortcut("⌫", "Edit"); shortcut("⌘ ↩", "Retry")
            } else if m.started && !m.running {
                shortcut("⌘ ↩", "Resume")
            } else if m.running && m.composer.raw.isEmpty && !m.prediction.isEmpty && m.settings.useThumb {
                shortcut(m.settings.typingHand.rawValue + " ⌘", "Accept “\(m.prediction)”")
            } else {
                shortcut(m.settings.useThumb ? m.settings.typingHand.rawValue + " ⌘" : "⌥ ↓", "Choices")
                if m.settings.undoShift { shortcut(m.settings.typingHand.rawValue + " ⇧", "Capitalize") }
                shortcut("Space", "Accept")
                shortcut("Esc", "Original")
            }
        }.lineLimit(1)
    }
    func shortcut(_ keys: String, _ name: String) -> some View {
        HStack(spacing: 6) {
            Text(keys).font(.system(size: 11, weight: .medium)).padding(.horizontal, 6).frame(height: 19)
                .background(softFill, in: RoundedRectangle(cornerRadius: 4))
            Text(name).caption()
        }
    }
    @ViewBuilder var review: some View {
        if let last = m.currentTrials.last {
            HStack(spacing: 12) {
                Button {
                    m.pause(); m.selected = last
                } label: {
                    HStack(spacing: 8) {
                        Text(m.exercise.isEmpty && last.target == nil ? "Review word" : "Last word")
                            .foregroundStyle(muted)
                        Text(last.raw.isEmpty ? "⌘" : last.raw).mono(12).foregroundStyle(muted)
                        Image(systemName: "arrow.right").foregroundStyle(muted)
                        Text(last.chosen).fontWeight(.medium)
                        if last.finalHit == false, let target = last.target {
                            Text("Expected “\(target)”").foregroundColor(coral)
                        }
                    }.lineLimit(1).frame(height: 30).contentShape(Rectangle())
                }.help(
                    m.exercise.isEmpty ? "Review keys and tell Zerkalo what you meant" : "Review the last word")
                Spacer(minLength: 0)
                Button {
                    m.page = .results
                } label: {
                    HStack {
                        Text("Results"); Image(systemName: "chevron.right")
                    }
                    .frame(height: 30).contentShape(Rectangle())
                }.fixedSize()
            }.font(.system(size: 12)).buttonStyle(.plain)
        } else {
            Color.clear
        }
    }
    func lengthLabel(_ count: Int) -> String { count == 1 ? "1 sentence" : "\(count) sentences" }
    func mode(_ name: String, guided: Bool) -> some View {
        let selected = guided != m.exercise.isEmpty
        return Button {
            if !selected {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.16)) {
                    if guided { m.newPassage() } else { m.requestLesson("") }
                }
            }
        } label: {
            Text(name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(selected ? ink : muted)
                .padding(.horizontal, 11).frame(height: 28)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(softFill)
                            .matchedGeometryEffect(id: "mode", in: modes)
                    }
                }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
struct KeySequence: View {
    let keys: String
    let progress: Int
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 3) {
                ForEach(Array(keys.enumerated()), id: \.offset) { index, letter in
                    Text(String(letter).uppercased()).mono(12)
                        .foregroundStyle(index < progress ? mint : index == progress ? ink : muted)
                        .frame(width: 20, height: 21)
                        .background(softFill, in: RoundedRectangle(cornerRadius: 4))
                }
            }.fixedSize()
            Text(keys).mono(13).lineLimit(1).truncationMode(.middle)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Keys \(keys)")
    }
}

// The keys double as a reference while the session is idle.
struct GuideKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1).offset(
            y: configuration.isPressed ? 1 : 0)
    }
}

struct KeyGuide: View {
    @ObservedObject var m: LabModel
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        let rows = PracticeDeck.layout(m.settings.typingHand)
        let next = m.nextKey
        let done = m.done
        let pressed = m.flash.lowercased()
        return VStack(spacing: 6) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    ForEach(rows[i].indices, id: \.self) { j in
                        let key = rows[i][j]
                        let symbol = m.pad?.output(String(key))
                        cap(
                            String(key), PracticeDeck.mirrors[key]?.uppercased() ?? "", next, done, pressed,
                            symbol: symbol)
                    }
                }.padding(.leading, CGFloat(i * 14)).padding(.trailing, CGFloat((2 - i) * 14))
            }
            HStack(spacing: 6) {
                if m.pad != nil {
                    cap("⇧", "", next, done, pressed).frame(width: 63).help("Next group of symbols")
                } else {
                    cap("⌘", "", next, done, pressed).frame(width: 63).help(
                        "Cycle choices or accept the next word")
                }
                cap("Space", "", next, done, pressed)
                cap("⌫", "", next, done, pressed).frame(width: 63)
            }.padding(.horizontal, 14)
        }
    }
    private func cap(
        _ key: String, _ mirror: String, _ next: String, _ done: Bool, _ pressed: String, symbol: String? = nil
    ) -> some View {
        let down = pressed == key.lowercased()
        let detail = symbol == nil ? mirror.uppercased() : key.uppercased()
        let hint = next == key
        return Button {
            m.tapKey(key)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: symbol ?? (key == "Space" ? key : key.uppercased())).font(
                    .system(size: key == "Space" ? 13 : 16, weight: .semibold, design: .rounded))
                if !detail.isEmpty {
                    Text(verbatim: detail).font(.system(size: 12, weight: .medium)).opacity(0.70)
                }
            }.foregroundColor(down || hint ? canvas : ink)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(down ? muted : hint ? ink : keySurface, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(keyRim))
                .background(RoundedRectangle(cornerRadius: 7).fill(keyShadow).offset(y: 1.5))
        }.buttonStyle(GuideKeyStyle())
            .animation(reduced || down ? nil : .easeOut(duration: 0.09), value: down)
            .disabled((done && key != "⌫") || (key == "⌘" && !m.settings.useThumb))
            .practiceTarget(key == "⇧" || key == "⌘" ? "modifier" : key).accessibilityLabel(
                (symbol ?? key) + " " + detail)
    }
}

// Use the keyboard's four-choice pages and selection indices in Practice.
// Keep this inside the existing fixed-height slot so the passage never moves.
struct Inspector: View {
    @ObservedObject var m: LabModel
    private let surface = paired(0xfefefe, 0x27282a)
    private let stroke = paired(0xd1d2d4, 0x444548)
    private let selection = paired(0x242527, 0xf3f2ed)
    private let selectedText = paired(0xffffff, 0x212224)

    var body: some View {
        if m.running, m.pad == nil, let model = m.composer.suggestions {
            HStack(spacing: 10) {
                HStack(spacing: 2) {
                    if model.words.count > 4 {
                        step(model.page.lowerBound - 1, "chevron.left", "Previous choices")
                    }
                    ForEach(model.page, id: \.self) { i in
                        choice(model, i)
                    }
                    if model.words.count > 4 {
                        step(model.page.upperBound, "chevron.right", "More choices")
                    }
                }
                .padding(5)
                .background(surface, in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(stroke))
                .shadow(color: .black.opacity(0.09), radius: 3, y: 1)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Word choices")
                if let index = m.alternativeTarget, !model.page.contains(index - 2) {
                    Button {
                        m.pick(index)
                    } label: {
                        Text("Choose “\(m.composer.formatted(m.composer.readings[index]))”")
                            .lineLimit(1).padding(.horizontal, 6)
                    }.buttonStyle(QuietButton()).frame(maxWidth: 155).layoutPriority(1)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 4)
        }
    }
    private func choice(_ model: Suggestions, _ i: Int) -> some View {
        let current = model.selected == i
        let original = model.original == i
        let label = original ? "As typed" : model.words[i]
        return Button {
            m.pick(i + 2)
        } label: {
            HStack(spacing: 7) {
                Text(label).lineLimit(1).truncationMode(.middle)
                    .font(.system(size: 12, weight: .semibold, design: original ? .monospaced : .default))
                if current { Image(systemName: "space").font(.system(size: 11, weight: .semibold)) }
            }
            .padding(.horizontal, 11).frame(
                minWidth: current ? 88 : 55, maxWidth: 125, minHeight: 29, maxHeight: 29
            )
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(current ? selectedText : original ? muted : ink)
            .background(current ? selection : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                if m.alternativeTarget == i + 2 {
                    RoundedRectangle(cornerRadius: 7).strokeBorder(muted.opacity(0.7)).allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).help(model.words[i])
            .accessibilityLabel(label).accessibilityAddTraits(current ? .isSelected : [])
            #if LAB_TEST && !SETTINGS_TEST
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { choiceFrames[label] = $0 }
            #endif
    }
    private func step(_ index: Int, _ icon: String, _ title: String) -> some View {
        let enabled = m.composer.readings.indices.contains(index + 2) && index >= 0
        return Button {
            m.pick(index + 2)
        } label: {
            Image(systemName: icon).frame(width: 22, height: 28)
        }.buttonStyle(QuietButton()).disabled(!enabled).opacity(enabled ? 1 : 0.3)
            .accessibilityLabel(title)
    }
}
struct AttemptList: View {
    @ObservedObject var m: LabModel
    let results: LabResults
    let session: Bool
    @State private var filter = AttemptFilter.all
    @State private var page = 0
    var body: some View {
        let rows = filter.rows(in: results.trials, newestFirst: session)
        let slice = PageSlice(rows.count, page: page)
        let guided = !results.guided.isEmpty
        LazyVStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Attempts").font(.system(size: 15, weight: .semibold))
                Text("\(rows.count)").caption().monospacedDigit()
                if guided {
                    FieldMenu(title: "Filter attempts", value: filter.rawValue, width: 115) {
                        Picker("Show attempts", selection: $filter) {
                            ForEach(AttemptFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.labelsHidden().pickerStyle(.inline)
                    }.onChange(of: filter) { _, _ in page = 0 }
                }
                Spacer()
                Pager(slice: slice, page: $page)
            }.id("attempt-list")
            Group {
                columns(["Keys", "First guess", "Accepted", "Target", "Result"]).caption()
                if rows.isEmpty { Text("No matching attempts").caption().padding(.vertical, 12) }
                ForEach(rows[slice.indices]) { t in
                    Divider()
                    Button {
                        m.pause(); m.selected = t
                    } label: {
                        columns([t.raw.isEmpty ? "⌘" : t.raw, t.guess, t.chosen, t.target ?? "—", t.result], t)
                    }.buttonStyle(.plain)
                }
            }
            if slice.pages > 1 {
                Pager(slice: slice, page: $page, returnTo: "attempt-list").frame(
                    maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
    func columns(_ labels: [String], _ trial: Trial? = nil) -> some View {
        HStack {
            ForEach(results.guided.isEmpty ? [0, 1, 2, 4] : [0, 1, 2, 3, 4], id: \.self) { i in
                Text(labels[i]).font(
                    .system(
                        size: trial == nil ? 12 : 13, design: i == 0 && trial != nil ? .monospaced : .default)
                )
                .foregroundColor(
                    trial == nil
                        ? muted
                        : i == 4
                            ? (trial?.finalHit == false ? coral : trial?.result == "Changed" ? ink : mint) : ink
                )
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            Image(systemName: "chevron.right").opacity(trial == nil ? 0 : 0.5)
        }.contentShape(Rectangle())
    }
}
