import SwiftUI

// US ANSI MacBook key widths, in units of the pitch between letter keys.
// A row spans 15 units, including the inverted-T arrow cluster.
private struct MacKey: Identifiable {
    let key: String
    let units: CGFloat
    let side: TypingHand?
    let icon: String?
    var id: String { (side?.rawValue ?? "") + key }

    init(_ key: String, _ units: CGFloat = 1, _ side: TypingHand? = nil, icon: String? = nil) {
        self.key = key
        self.units = units
        self.side = side
        self.icon = icon
    }
    static func letters(_ keys: String) -> [MacKey] { keys.map { MacKey(String($0)) } }
    static let functionIcons = [
        "sun.min", "sun.max", "rectangle.3.group", "magnifyingglass", "mic", "moon",
        "backward.fill", "playpause.fill", "forward.fill", "speaker.slash.fill", "speaker.wave.1.fill",
        "speaker.wave.3.fill",
    ]
    static let functions = functionIcons.enumerated().map { MacKey("F\($0.offset + 1)", icon: $0.element) }
    static let rows: [[MacKey]] = [
        [MacKey("Esc", 1.5)] + functions + [MacKey("Touch ID", 1.5, icon: "circle")],
        letters("`1234567890-=") + [MacKey("⌫", 2)],
        [MacKey("tab", 1.5)] + letters("qwertyuiop[]") + [MacKey("\\", 1.5)],
        [MacKey("caps lock", 1.75)] + letters("asdfghjkl;'") + [MacKey("Return", 2.25)],
        [MacKey("⇧", 2.25, .left)] + letters("zxcvbnm,./") + [MacKey("⇧", 2.75, .right)],
        [
            MacKey("fn", icon: "globe"), MacKey("⌃"), MacKey("⌥", 1, .left), MacKey("⌘", 1.25, .left),
            MacKey("Space", 5.5), MacKey("⌘", 1.25, .right), MacKey("⌥", 1, .right),
            MacKey("←"), MacKey("↑↓"), MacKey("→"),
        ],
    ]
}

struct KeyGuide: View {
    @ObservedObject var m: LabModel
    @Environment(\.accessibilityReduceMotion) var reduced
    private let gap: CGFloat = 4
    private let active = paired(0xe2eeea, 0x263b36)
    private let accent = paired(0x13634f, 0xa4ead1)
    private let shadow = paired(0xc7e4da, 0x355349)
    private var hand: TypingHand { m.settings.typingHand }

    var body: some View {
        GeometryReader { proxy in
            let pitch = (proxy.size.width + gap) / 15
            let height = (proxy.size.height - gap * 5) / 6
            VStack(spacing: gap) {
                ForEach(MacKey.rows.indices, id: \.self) { index in
                    HStack(alignment: .bottom, spacing: gap) {
                        ForEach(MacKey.rows[index]) { item in
                            if item.key == "↑↓" {
                                VStack(spacing: 2) {
                                    cap(MacKey("↑"), height: (height - 2) / 2)
                                    cap(MacKey("↓"), height: (height - 2) / 2)
                                }.frame(width: pitch - gap)
                            } else {
                                cap(item, height: ["←", "→"].contains(item.key) ? (height - 2) / 2 : height)
                                    .frame(width: pitch * item.units - gap)
                            }
                        }
                    }.frame(height: height)
                }
            }
        }.accessibilityElement(children: .contain).accessibilityLabel(hand.rawValue + " hand keyboard")
    }

    private func action(_ item: MacKey, activeKey: Bool) -> String? {
        if m.done { return item.key == "⌫" ? "⌫" : nil }
        if let side = item.side, side != hand { return nil }
        switch item.key {
        case "Space", "⌫", "Esc": return item.key
        case "Return": return m.lastDraft || m.pad != nil ? "Return" : nil
        case "⌘": return m.settings.useThumb && m.pad == nil ? "⌘" : nil
        case "⇧": return m.pad != nil || m.settings.undoShift ? "⇧" : nil
        case "⌥": return m.exercise.isEmpty && m.settings.symbolShortcut != false ? "⌥" : nil
        default:
            guard let ch = item.key.first, item.key.count == 1 else { return nil }
            if activeKey { return item.key }
            if m.exercise.isEmpty && ch.isASCII && (ch.isNumber || ch.isPunctuation || ch.isSymbol) {
                return item.key
            }
            return nil
        }
    }

    private func cap(_ item: MacKey, height: CGFloat) -> some View {
        let key = item.key
        let ch = key.count == 1 ? key.first : nil
        let pair = ch.flatMap { PracticeDeck.mirrors[$0] }.map { String($0) }
        let typing = pair != nil && ch.map(hand.handles) == true
        let symbol = typing ? m.pad?.output(key) : nil
        let mirror = typing && symbol == nil ? pair : nil
        let pressed = m.flash.lowercased()
        let down = !pressed.isEmpty && pressed == key.lowercased() && (item.side == nil || item.side == hand)
        let reflected = !typing && m.pad == nil && pair == pressed
        let hint = !m.done && m.pad == nil && m.nextKey == key
        let tint = down ? accent : reflected ? shadow : typing ? active : keySurface
        let text = down ? canvas : reflected ? accent : typing || hint ? ink : muted
        let action = action(item, activeKey: typing)
        let label = symbol ?? (key == "Space" ? "space" : key.count == 1 ? key.uppercased() : key.lowercased())
        let small = height < 20
        let shape = RoundedRectangle(cornerRadius: small ? 4 : 6, style: .continuous)
        return Button {
            if let action { m.tapKey(action) }
        } label: {
            Group {
                if let icon = item.icon {
                    Image(systemName: icon).font(.system(size: key == "Touch ID" ? 19 : 11))
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: label).font(
                            .system(size: small || key.count > 1 ? 10.5 : 14, weight: .medium))
                        if let detail = symbol != nil ? key : mirror {
                            Text(verbatim: detail.uppercased()).font(.system(size: 10, weight: .medium))
                                .opacity(0.65)
                        }
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.78).foregroundStyle(text)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(tint, in: shape)
            .overlay(shape.strokeBorder(hint ? accent : keyRim, lineWidth: hint ? 1.5 : 0.5))
            .background(shape.fill(keyShadow).offset(y: 1))
        }
        .buttonStyle(GuideKeyStyle()).disabled(action == nil)
        .animation(reduced || down || reflected ? nil : .easeOut(duration: 0.12), value: pressed)
        .practiceTarget(item.id)
        .accessibilityLabel(
            (item.side.map { $0.rawValue + " " } ?? "") + key
                + (symbol.map { ", " + $0 } ?? mirror.map { ", mirrors " + $0 } ?? "")
        )
        .accessibilityHint(hint ? "Next key" : "")
    }
}
