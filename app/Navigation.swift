import SwiftUI

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minHeight: 28).contentShape(Rectangle())
            .foregroundStyle(configuration.isPressed ? ink : muted)
            .modifier(HoverFill(pressed: configuration.isPressed))
    }
}
struct HoverFill: ViewModifier {
    let pressed: Bool
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) var reduced
    func body(content: Content) -> some View {
        content.background(
            softFill.opacity(pressed ? 1 : hover ? 0.6 : 0), in: RoundedRectangle(cornerRadius: 7)
        )
        .onHover { hover = $0 }
        .animation(reduced ? nil : .easeOut(duration: 0.1), value: hover)
    }
}

struct Search: View {
    @ObservedObject var m: LabModel
    @State private var query = ""
    @State private var selection = 0
    @FocusState private var focused: Bool
    func topic(_ page: Page) -> String {
        switch page {
        case .practice: "Guided tests and free typing"
        case .exercises: "Adaptive practice, collections and drills"
        case .results: "Speed, accuracy, word review and export"
        case .archive: "Saved tests, progress and replay"
        case .typing:
            "Hand, caps, punctuation, typos, corrections, predictions, suggestion panel, learning, learned patterns and shortcuts"
        case .words: "Personal vocabulary and phrases"
        case .rules: "Keyboard settings for individual apps"
        case .sessions: "Activity and learned choices by app, your choices, same keys, previous word"
        }
    }
    var matches: [Page] {
        Page.allCases.filter {
            query.isEmpty
                || ($0.rawValue + " " + topic($0)
                    + ($0 == .typing ? " appearance learned assistance reset learning" : ""))
                    .localizedCaseInsensitiveContains(query)
        }
    }
    var current: Page? { matches.indices.contains(selection) ? matches[selection] : matches.first }
    func visit(_ page: Page) {
        m.searching = false
        m.page = page
    }
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(muted)
                TextField("Search Zerkalo", text: $query).textFieldStyle(.plain).font(.system(size: 16))
                    .focused($focused).onSubmit { if let current { visit(current) } }
                    .onChange(of: query) { _, _ in selection = 0 }
                    .onKeyPress(.downArrow) {
                        selection = min(selection + 1, max(0, matches.count - 1)); return .handled
                    }
                    .onKeyPress(.upArrow) {
                        selection = max(0, selection - 1); return .handled
                    }
                Button("Cancel") { m.searching = false }.keyboardShortcut(.cancelAction)
            }.padding(8)
            Divider()
            if matches.isEmpty { Text("No matching pages").foregroundStyle(muted).padding() }
            ForEach(matches, id: \.self) { page in
                Button {
                    visit(page)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: page.symbol).frame(width: 24)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(page.rawValue).fontWeight(.semibold)
                            Text(topic(page)).caption()
                        }
                        Spacer()
                        if page == current { Image(systemName: "return").foregroundColor(muted) }
                    }.padding(9).frame(height: 48)
                        .background(page == current ? softFill : canvas, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(page == current ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }.padding(14).frame(width: 500, height: 90 + CGFloat(Page.allCases.count) * 58).background(canvas)
            .onAppear { focused = true }
    }
}

struct NavLink: View {
    @ObservedObject var m: LabModel
    let page: Page
    let selection: Namespace.ID
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var hover = false
    var body: some View {
        let selected = m.page == page || (m.page == .exercises && page == .practice)
        Button {
            m.page = page
        } label: {
            HStack(spacing: 9) {
                Image(systemName: page.symbol).frame(width: 19).font(.system(size: 14, weight: .medium))
                    .foregroundStyle(selected ? ink : muted)
                Text(page.rawValue).font(.system(size: 13, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? ink : muted)
                Spacer()
            }.padding(.horizontal, 9).frame(height: 31)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 8).fill(activeFill)
                            .matchedGeometryEffect(id: "page", in: selection)
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(activeFill.opacity(hover ? 0.58 : 0))
                    }
                }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
            .animation(reduced ? nil : .easeOut(duration: 0.16), value: selected)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
struct Badge: View {
    let text: String
    var tone: Color = ink
    var body: some View {
        Text(text).font(.system(size: 11.5, weight: .medium)).foregroundColor(tone)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(
                tone == mint
                    ? paired(0xdaf3e4, 0x203b30) : tone == coral ? paired(0xffe6e2, 0x432527) : softFill,
                in: RoundedRectangle(cornerRadius: 6))
    }
}
