import SwiftUI

protocol SettingOption: CaseIterable, RawRepresentable, Hashable where RawValue == String {
    var explanation: String { get }
}

extension Theme: SettingOption {
    var explanation: String {
        switch self {
        case .system: "Follow the appearance of your Mac."
        case .light: "Keep Zerkalo light throughout the day."
        case .dark: "Keep Zerkalo dark throughout the day."
        }
    }
}
extension TypingHand: SettingOption {
    var explanation: String {
        switch self {
        case .left: "Type on the left. S can stand for L, and F for J."
        case .right: "Type on the right. Semicolon can stand for A, and L for S."
        }
    }
}
extension Correction: SettingOption {
    var explanation: String {
        switch self {
        case .careful: "Only resolve words that match your keys exactly."
        case .balanced: "Fix likely slips and leave uncertain ones for you."
        case .bold: "Try more typo fixes, even with weaker matches."
        case .disabled: "Pass keys through unchanged in other apps. Practice uses Balanced."
        }
    }
}
extension Prediction: SettingOption {
    var explanation: String {
        switch self {
        case .off: "Stop suggesting the next word after Space."
        case .phrases: "Suggest the next word from familiar phrases."
        }
    }
}
extension Caps: SettingOption {
    var explanation: String {
        switch self {
        case .off: "Keep the case you type."
        case .standard: "Capitalize sentence starts and “I”."
        case .strong: "Also capitalize “I” before hand detection finishes."
        }
    }
}
extension Punctuation: SettingOption {
    var explanation: String {
        switch self {
        case .off: "Keep your punctuation."
        case .standard: "Restore missing apostrophes in clear contractions."
        case .strong: "Also turn a final period into a question mark for direct questions."
        }
    }
}
extension Typos: SettingOption {
    var explanation: String {
        switch self {
        case .off: "Skip extra checks for swapped and repeated keys."
        case .standard: "Fix clear letter swaps when you finish a word."
        case .strong: "Also check for missed double presses on shared keys."
        }
    }
}
extension Panels: SettingOption {
    var explanation: String {
        switch self {
        case .adaptive: "Show close calls like “would” and “world”."
        case .full: "Show the full list whenever a word has alternatives."
        case .manual: "Tap your side’s Command key to reveal choices. Edits can still show them."
        }
    }
}

func choiceMenu<Value: SettingOption>(_ title: String, _ selection: Binding<Value>) -> some View {
    SettingMenu(title: title, selection: selection)
}
private struct SettingMenu<Value: SettingOption>: View {
    let title: String
    @Binding var selection: Value
    @State private var open = false
    var body: some View {
        Button {
            open.toggle()
        } label: {
            FieldLabel(value: selection.rawValue)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title).accessibilityValue(selection.rawValue)
        .settingsTarget("menu-" + title)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            SettingChoices(selection: $selection) { open = false }
        }
    }
}

struct SettingChoices<Value: SettingOption>: View {
    @Binding var selection: Value
    let dismiss: () -> Void
    @State private var hovered: Value?
    @FocusState private var focus: Value?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(Value.allCases), id: \.self) { option in
                Button {
                    selection = option
                    dismiss()
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                            .opacity(selection == option ? 1 : 0)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(option.rawValue).font(.system(size: 13, weight: .medium))
                            Text(option.explanation).caption().fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        }
                    }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            (hovered ?? focus) == option ? softFill : .clear,
                            in: RoundedRectangle(cornerRadius: 7)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).focused($focus, equals: option)
                .onHover { over in hovered = over ? option : nil }
                .accessibilityLabel(option.rawValue).accessibilityHint(option.explanation)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }.padding(6).frame(width: 328).foregroundStyle(ink)
            .onAppear { focus = selection }
            .onMoveCommand { direction in
                let values = Array(Value.allCases)
                guard let i = values.firstIndex(of: focus ?? selection), direction == .up || direction == .down
                else { return }
                hovered = nil
                focus = values[(i + (direction == .up ? -1 : 1) + values.count) % values.count]
            }
            .onKeyPress(.return) {
                selection = focus ?? selection
                dismiss()
                return .handled
            }
            .onExitCommand { dismiss() }
    }
}
