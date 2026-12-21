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
                    KeySequence(keys: Composer.keys(for: target, hand: trial.hand ?? .right), progress: 0)
                    Spacer()
                    if trial.guess != trial.chosen {
                        Text(trial.guess).foregroundStyle(muted).help("First guess")
                        Image(systemName: "arrow.right").caption()
                    }
                    Text(trial.chosen).fontWeight(.medium)
                        .foregroundStyle(trial.finalHit == false ? coral : ink)
                        .help("Accepted")
                }.lineLimit(1).accessibilityElement(children: .combine)
                    .accessibilityHint("First guess \(trial.guess), accepted \(trial.chosen)")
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
                resolution(step, size: 18)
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
    private func resolution(_ step: Stroke, size: CGFloat) -> some View {
        HStack(spacing: 8) {
            if !step.raw.isEmpty && step.raw != step.suggestion && !step.suggestion.isEmpty {
                Text(step.raw).mono(size).foregroundStyle(muted)
                Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(muted)
            }
            let value = step.suggestion.isEmpty ? step.raw : step.suggestion
            Text(value.isEmpty ? "—" : value).mono(size).layoutPriority(1)
        }.lineLimit(1)
    }

    private func row(_ i: Int, mistake: Character?) -> some View {
        let s = trial.steps[i]
        let others = s.alternatives.filter { $0 != s.suggestion }
        let detail = [s.reason, s.confidence, others.joined(separator: ", ")].filter { !$0.isEmpty }.joined(
            separator: " · ")
        return Button {
            playing = false; cursor = i
        } label: {
            HStack(spacing: 12) {
                Text("\(s.ms) ms").mono(11).foregroundColor(muted).frame(width: 70, alignment: .trailing)
                Text(s.key).mono(12).foregroundColor(mistake == nil ? ink : coral)
                    .padding(.horizontal, 5).frame(minWidth: 24, minHeight: 23)
                    .background(i == cursor ? canvas : softFill, in: RoundedRectangle(cornerRadius: 4))
                    .frame(width: 54)
                resolution(s, size: 13)
                Spacer()
                if let mistake {
                    Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(muted)
                    ShortcutKey(mistake.uppercased())
                } else if !others.isEmpty {
                    Text(others.prefix(3).joined(separator: "   ")).caption()
                }
            }.padding(8).background(i == cursor ? softFill : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).lineLimit(1).help(detail)
            .accessibilityHint((mistake.map { "Expected " + $0.uppercased() + ". " } ?? "") + detail)
            .accessibilityAddTraits(i == cursor ? .isSelected : [])
    }
}
