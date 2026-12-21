import SwiftUI

/// A guided example, separate from Practice. No text buffer, reports or training.
/// Only the number of matched keys survives between presses.
struct WelcomeLesson {
    static let word = "hello"
    let hand: TypingHand
    private(set) var position = 0
    private(set) var missed = false

    var keys: [String] {
        Composer.keys(for: Self.word, hand: hand).map { String($0) } + [" "]
    }
    var complete: Bool { position == keys.count }
    var next: String? { complete ? nil : keys[position] }
    var instruction: String {
        if complete { return "Word accepted" }
        if next == " " { return "Space to accept" }
        if missed { return "Try " + (next ?? "").uppercased() + " again" }
        return "One key, two letters"
    }

    mutating func press(_ key: String) {
        if key == "delete" {
            position = max(0, position - 1)
            missed = false
        } else if let next {
            missed = key.lowercased() != next
            if !missed { position += 1 }
        }
    }
}

struct WelcomeView: View {
    @ObservedObject var m: LabModel
    let lesson: WelcomeLesson
    @Environment(\.accessibilityReduceMotion) private var reduced
    @FocusState private var focused: Bool

    private func lessonKey(_ key: String, at index: Int) -> some View {
        let active = index == lesson.position
        let label = key == " " ? "Space" : key.uppercased()
        let hint: String = key == " " ? "Accept hello" : "Types " + String(Array(WelcomeLesson.word)[index])
        return Button {
            m.welcome?.press(key)
            focused = true
        } label: {
            Text(label).font(.system(size: 14, weight: .medium))
                .frame(width: key == " " ? 78 : 40, height: 38)
                .foregroundStyle(active ? canvas : (index < lesson.position ? muted : ink))
                .background(active ? ink : keySurface, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(keyRim))
        }.buttonStyle(.plain).disabled(lesson.complete)
            .settingsTarget("welcome-key-" + String(index))
            .accessibilityLabel(active ? "Next key, " + label : label)
            .accessibilityHint(hint)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
                    .accessibilityHidden(true)
                Text("Welcome to Zerkalo").font(.system(size: 18, weight: .semibold))
                Spacer()
            }
            HStack {
                Text("Typing hand").foregroundStyle(muted)
                Spacer()
                Picker(
                    "Typing hand",
                    selection: Binding(
                        get: { lesson.hand },
                        set: {
                            m.welcome = WelcomeLesson(hand: $0); focused = true
                        }
                    )
                ) {
                    Text("Left").tag(TypingHand.left)
                    Text("Right").tag(TypingHand.right)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 148)
            }.padding(.top, 20)
            VStack(spacing: 14) {
                HStack(spacing: 1) {
                    ForEach(Array(WelcomeLesson.word.enumerated()), id: \.offset) { i, letter in
                        Text(String(letter)).foregroundStyle(i < lesson.position ? ink : muted.opacity(0.6))
                    }
                    if lesson.complete {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 19))
                            .foregroundStyle(mint).padding(.leading, 8)
                    }
                }.mono(36).accessibilityElement(children: .ignore)
                    .accessibilityLabel(lesson.complete ? "Hello accepted" : "Type hello")
                HStack(spacing: 6) {
                    ForEach(Array(lesson.keys.enumerated()), id: \.offset) { i, key in
                        lessonKey(key, at: i)
                    }
                }
                HStack(spacing: 7) {
                    if let key = lesson.next, key != " ", !lesson.missed {
                        ShortcutKey(key.uppercased())
                        Image(systemName: "arrow.right").font(.system(size: 10))
                        let letter = String(Array(WelcomeLesson.word)[lesson.position])
                        ForEach([key, Composer.keys(for: key, hand: lesson.hand.other)], id: \.self) { value in
                            Text(value).mono(15).foregroundStyle(value == letter ? ink : muted)
                                .underline(value == letter)
                        }
                    } else {
                        Text(lesson.instruction).foregroundStyle(lesson.missed ? coral : muted)
                    }
                }.frame(height: 20).accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        lesson.next.map {
                            $0 == " " || lesson.missed
                                ? lesson.instruction
                                : "Press " + $0.uppercased() + " for "
                                    + String(Array(WelcomeLesson.word)[lesson.position])
                        } ?? lesson.instruction
                    )
                    .accessibilityAddTraits(.updatesFrequently)
            }
            .frame(maxWidth: .infinity).frame(height: 174)
            .background(plate, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle()).onTapGesture { focused = true }
            .padding(.vertical, 18)
            .animation(reduced ? nil : .easeOut(duration: 0.13), value: lesson.position)
            HStack(spacing: 6) {
                Image(systemName: "lock").accessibilityHidden(true)
                Text("On this Mac only. This example isn’t saved.")
            }.caption()
            Divider().padding(.vertical, 18)
            HStack {
                if lesson.complete {
                    Button("Practice") { m.finishWelcome(setup: false) }
                        .buttonStyle(Action(primary: m.keyboard.enabled))
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Skip") { m.finishWelcome(setup: false) }
                        .buttonStyle(.plain).foregroundStyle(muted)
                        .keyboardShortcut(.cancelAction)
                }
                Spacer()
                if lesson.complete && !m.keyboard.enabled {
                    Button("Set up keyboard…") { m.finishWelcome(setup: true) }
                        .buttonStyle(Action(primary: true))
                } else if !lesson.complete {
                    Text("Type or click the highlighted key").caption()
                }
            }.frame(height: 28)
        }
        .font(.system(size: 13)).padding(26).frame(width: 456)
        .fixedSize(horizontal: false, vertical: true)
        .background(canvas).foregroundStyle(ink).tint(ink)
        .focusable().focusEffectDisabled().focused($focused)
        .onAppear { focused = true }
        .onKeyPress(phases: .down) { event in
            if event.key == .escape {
                m.showingSetup = false
                return .handled
            }
            guard event.modifiers.intersection([.command, .control, .option]).isEmpty else { return .ignored }
            if event.key == .delete || event.characters == "\u{7f}" {
                m.welcome?.press("delete")
            } else if event.characters == " " || event.characters.first?.isLetter == true {
                m.welcome?.press(event.characters)
            } else {
                return .ignored
            }
            return .handled
        }
    }
}
