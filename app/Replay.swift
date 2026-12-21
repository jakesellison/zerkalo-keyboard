import SwiftUI

struct KeyDrills: View {
    @ObservedObject var m: LabModel
    @State private var expanded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    expanded.toggle()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption)
                        Text("Practice a key").font(.headline)
                    }.frame(height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Spacer()
                if let key = m.deck.focusKey {
                    Text("Suggested").caption()
                    keyButton(PracticeDeck.physical(key, hand: m.settings.typingHand))
                }
            }
            if expanded {
                let rows = PracticeDeck.layout(m.settings.typingHand)
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        ForEach(rows[i], id: \.self) { key in keyButton(key) }
                    }.padding(.leading, CGFloat(i * 12))
                }
            }
        }
    }
    func keyButton(_ key: Character) -> some View {
        let mirror = PracticeDeck.mirrors[key]?.uppercased() ?? ""
        return Button {
            m.drill(key)
        } label: {
            HStack(spacing: 10) {
                Text(key.uppercased()).fontWeight(.semibold)
                Text(mirror).foregroundStyle(muted)
            }.mono(14).frame(width: 75, height: 34)
                .background(keySurface, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(keyRim))
        }.buttonStyle(GuideKeyStyle()).accessibilityLabel("Practice \(key.uppercased()) and \(mirror)")
            .help("Eight words using the \(key.uppercased()) key")
    }
}

struct TraceView: View {
    let trial: Trial
    let practice: (PracticeSet) -> Void
    let label: (String) -> Void
    @State private var intended = ""
    @State private var cursor = 0
    @State private var playing = false
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let analysis = trial.inputAnalysis
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Text(trial.target ?? trial.chosen).font(.system(size: 21, weight: .semibold)).lineLimit(1)
                Text(
                    "\(trial.steps.count) steps · \(trial.duration.formatted(.number.precision(.fractionLength(1))))s"
                ).caption()
                Spacer()
                if let key = analysis.mistakes[cursor] ?? analysis.slips.first {
                    Button("Practice \(key.uppercased())") {
                        practice(PracticeDeck().drill(key, including: trial.target))
                        dismiss()
                    }.buttonStyle(Action())
                }
                Button("Done") { dismiss() }.buttonStyle(Action(primary: true)).keyboardShortcut(.cancelAction)
            }
            if let target = trial.target {
                HStack {
                    Text("Target keys").caption()
                    Text(Composer.keys(for: target, hand: trial.hand ?? .right).uppercased()).mono().lineLimit(
                        1)
                    Spacer()
                    Text("First guess  \(trial.guess)     Accepted  \(trial.chosen)").caption().lineLimit(1)
                }
            } else {
                HStack {
                    TextField("What word did you mean?", text: $intended)
                    Button("Set target") {
                        label(intended); dismiss()
                    }
                    .disabled(
                        intended.isEmpty || intended.count > 48
                            || !intended.allSatisfy { $0.isASCII && $0.isLetter })
                }
            }
            if !trial.steps.isEmpty {
                replay(trial.steps[cursor], mistake: analysis.mistakes[cursor])
                Divider()
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(trial.steps.indices, id: \.self) { i in
                                row(i, mistake: analysis.mistakes[i]).id(i)
                            }
                        }
                    }
                    .onChange(of: cursor) { _, value in
                        withAnimation(reduceMotion || playing ? nil : .easeOut(duration: 0.13)) {
                            reader.scrollTo(value, anchor: .center)
                        }
                    }
                }
            }
        }.padding(24).frame(width: 650, height: 495).background(canvas).foregroundStyle(ink)
            .task(id: playing) {
                guard playing else { return }
                while cursor + 1 < trial.steps.count {
                    let delay = Self.delay(from: trial.steps[cursor], to: trial.steps[cursor + 1])
                    do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                    guard !Task.isCancelled, playing else { return }
                    cursor += 1
                }
                playing = false
            }
    }

    // Preserve the rhythm while keeping rapid events legible and long pauses short.
    static func delay(from: Stroke, to: Stroke) -> Int { min(900, max(160, to.ms - from.ms)) }

    private func replay(_ step: Stroke, mistake: Character?) -> some View {
        VStack(spacing: 13) {
            HStack(spacing: 12) {
                Text(step.key).mono(15).padding(.horizontal, 10).frame(minWidth: 42, minHeight: 36)
                    .background(softFill, in: RoundedRectangle(cornerRadius: 7))
                    .foregroundStyle(mistake == nil ? ink : coral)
                Text(step.raw.isEmpty ? "—" : step.raw).mono(18)
                Image(systemName: "arrow.right").foregroundStyle(muted)
                Text(step.suggestion.isEmpty ? "—" : step.suggestion).mono(18)
                Spacer()
                if let mistake {
                    Text("Expected \(mistake.uppercased())").foregroundStyle(coral)
                } else {
                    Text(step.reason).caption()
                }
            }.lineLimit(1)
            HStack(spacing: 10) {
                Button {
                    if !playing && cursor == trial.steps.count - 1 { cursor = 0 }
                    playing.toggle()
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").frame(width: 24, height: 26)
                }.buttonStyle(.plain).accessibilityLabel(playing ? "Pause" : "Play keystrokes")
                if trial.steps.count > 1 {
                    Slider(
                        value: Binding(
                            get: { Double(cursor) },
                            set: {
                                playing = false; cursor = Int($0)
                            }),
                        in: 0...Double(trial.steps.count - 1), step: 1
                    )
                    .accessibilityLabel("Replay step")
                }
                Text("\(cursor+1) / \(trial.steps.count)").mono(12).foregroundStyle(muted).frame(
                    width: 72, alignment: .trailing)
            }
        }
    }
    private func row(_ i: Int, mistake: Character?) -> some View {
        let s = trial.steps[i]
        let others = s.alternatives.filter { $0 != s.suggestion }
        return Button {
            playing = false; cursor = i
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text("\(s.ms) ms").mono(11).foregroundColor(muted).frame(width: 76, alignment: .trailing)
                Text(s.key).mono().foregroundColor(mistake == nil ? ink : coral).frame(width: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(s.raw)  →  \(s.suggestion)").mono()
                    Text(([s.reason] + others).filter { !$0.isEmpty }.joined(separator: "  ·  ")).caption()
                        .lineLimit(2)
                }
                Spacer()
                if let mistake {
                    Text("Use \(mistake.uppercased())").font(.caption).foregroundStyle(coral)
                } else {
                    Text(s.confidence).caption()
                }
            }.padding(8).background(i == cursor ? softFill : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(i == cursor ? .isSelected : [])
    }
}
