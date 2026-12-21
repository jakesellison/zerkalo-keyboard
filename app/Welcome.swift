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
        if complete { return "Space accepts the word. Try another in Practice." }
        if missed {
            return next == " " ? "Press Space to finish." : "Try " + (next ?? "").uppercased() + " next."
        }
        if next == " " { return "Press Space to accept “hello”." }
        if position == 0 { return "Each key can type two letters." }
        let letter = String(Array(Self.word)[position]).uppercased()
        let key = keys[position].uppercased()
        if key != letter { return "Press \(key) for its mirror, \(letter)." }
        if keys[position] == keys[position - 1] { return "Press \(key) again for the second \(letter)." }
        return "Press \(key) for \(letter)."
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
                        let active = i == lesson.position
                        let label = key == " " ? "Space" : key.uppercased()
                        Button {
                            m.welcome?.press(key)
                            focused = true
                        } label: {
                            Text(label).font(.system(size: 14, weight: .medium))
                                .frame(width: key == " " ? 78 : 40, height: 38)
                                .foregroundStyle(active ? canvas : (i < lesson.position ? muted : ink))
                                .background(active ? ink : keySurface, in: RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(keyRim))
                        }.buttonStyle(.plain).disabled(lesson.complete)
                            .settingsTarget("welcome-key-" + String(i))
                            .accessibilityLabel(active ? "Next key, " + label : label)
                    }
                }
                Text(lesson.instruction).foregroundStyle(lesson.missed ? coral : muted)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            .frame(maxWidth: .infinity).frame(height: 174)
            .background(plate, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle()).onTapGesture { focused = true }
            .padding(.vertical, 18)
            .animation(reduced ? nil : .easeOut(duration: 0.13), value: lesson.position)
            HStack(spacing: 6) {
                Image(systemName: "lock").accessibilityHidden(true)
                Text("Your typing stays on this Mac. This example isn’t saved.")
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
