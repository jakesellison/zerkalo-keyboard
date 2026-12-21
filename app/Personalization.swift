import SwiftUI

// Examples are generated from the common dictionary, never from typed passages.
// Compare the same one-handed input on an isolated decoder. No profile
// changes, next-word requests or shared Practice state escape this preview.
struct ProfileExample: Equatable {
    let word: String
    let raw: String
    let highlight: Int?
    let missing: Character?
    let before: [String]
    let after: [String]
    var changesSpace: Bool { before.first != after.first }
}

// Keep practice evidence on the rule. Display words are probes, never training counts.
struct ProfilePattern: Equatable {
    let label: String
    let title: String
    let evidence: String
    struct Slip: Equatable {
        let pressed: Character
        let expected: Character
        let letter: Character
    }
    let slip: Slip?
    let examples: [ProfileExample]
    var changesSpace: Bool { examples.first?.changesSpace == true }

    static func patterns(settings: Settings, hand: TypingHand, history: PracticeLearning.Evidence? = nil)
        -> [ProfilePattern]
    {
        let name = hand.rawValue
        let counts = settings.practiceCounts?[name] ?? PracticeCounts()
        let base = settings.practiceProfiles?[name]
        let profile = counts.applying(to: base)
        guard profile.count > 0, let url = Bundle.main.url(forResource: "words", withExtension: "txt"),
            let contents = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        let words = contents.split(separator: " ").prefix(10000).map(String.init)
        let decoder = Engine(hand: hand)
        let guided = history?.profile == base ? history : nil
        var groups = [ProfilePattern]()
        var samples = [ProfileExample]()
        func collect(_ label: String, _ title: String, _ info: String, slip: Slip? = nil) {
            guard !samples.isEmpty else { return }
            groups.append(
                ProfilePattern(label: label, title: title, evidence: info, slip: slip, examples: samples))
            samples.removeAll()
        }
        func evidence(_ n: Int?, _ runs: Int?, _ more: Int?) -> String {
            let total = (n ?? 0) + (more ?? 0)
            guard total > 0 else { return "Learned in Practice" }
            if let runs, (more ?? 0) == 0 { return "\(total) slips in \(runs) tests" }
            return "\(total) practice examples"
        }
        func compare(
            _ word: String, _ raw: String, _ i: Int?, without: PracticeProfile, missing: Character? = nil,
            prefix: String = ""
        ) -> Bool {
            guard !raw.isEmpty else { return false }
            func choices(_ personal: PracticeProfile?) -> [String] {
                decoder.usePractice(personal)
                let result = decoder.decode(raw, prefix, false, true, "", personal != nil)
                let accepted = result[1]
                return [accepted] + result.dropFirst(2).filter { $0 != accepted }
            }
            let before = choices(nil)
            let after = choices(profile)
            // Only demonstrate an actual difference. A saved phrase, exact
            // match or stronger default may make a given example unsuitable.
            if missing == nil {
                guard after.first == word, before.first != word else { return false }
            } else {
                guard after.first == before.first, after.dropFirst().first == word, !before.contains(word)
                else { return false }
            }
            // A second learned rule can cause the same change. Credit this
            // pattern only if removing it takes away the illustrated effect.
            let ablated = choices(without)
            guard missing == nil ? ablated.first != word : !ablated.contains(word) else { return false }
            samples.append(
                ProfileExample(
                    word: word, raw: raw, highlight: i, missing: missing,
                    before: Array(before.prefix(2)), after: Array(after.prefix(2))))
            return true
        }
        let common = words.prefix(3000).filter { (4...9).contains($0.count) }
        for pair in profile.substitutions.keys.sorted(by: {
            let a = profile.substitutions[$0] ?? 0, b = profile.substitutions[$1] ?? 0
            return a == b ? $0 < $1 : a > b
        }) {
            guard pair.count == 2, let letter = pair.first, let pressed = pair.last else { continue }
            let names: [Character: String] = [",": "comma", ";": "semicolon", ".": "period", "/": "slash"]
            let key = names[pressed] ?? pressed.uppercased()
            guard let expected = Composer.keys(for: String(letter), hand: hand).first else { continue }
            let intended = names[expected] ?? expected.uppercased()
            var without = profile
            without.substitutions[pair] = nil
            var tries = 0
            for word in common where word.contains(letter) {
                guard let i = Array(word).firstIndex(of: letter) else { continue }
                var keys = Array(Composer.keys(for: word, hand: hand))
                keys[i] = pressed
                tries += 1
                _ = compare(word, String(keys), i, without: without)
                if samples.count == 3 || tries >= 32 { break }
            }
            let title =
                expected == letter
                ? "You sometimes press \(key) instead of \(letter.uppercased())."
                : "For \(letter.uppercased()), you sometimes press \(key) instead of \(intended)."
            collect(
                "\(key.capitalized) for \(letter.uppercased())", title,
                evidence(guided?.counts[pair], guided?.runs[pair], counts.substitutions[pair]),
                slip: Slip(pressed: pressed, expected: expected, letter: letter))
        }
        for (raw, word) in profile.omissions.sorted(by: { $0.key < $1.key }) {
            var without = profile
            without.omissions[raw] = nil
            _ = compare(word, raw, 0, without: without, missing: Composer.keys(for: word, hand: hand).first)
            var info = "Word-specific"
            if let n = guided?.skipped[raw], let total = guided?.attempts[word] {
                info = "\(n) of \(total) attempts"
            }
            collect("First key · \(word)", "You sometimes skip the first key in “\(word)”.", info)
        }
        if profile.missedRepeats {
            var without = profile
            without.missedRepeats = false
            var tries = 0
            for word in common {
                var keys = Array(Composer.keys(for: word, hand: hand))
                guard let i = keys.indices.dropFirst().first(where: { keys[$0] == keys[$0 - 1] }) else {
                    continue
                }
                let missing = keys.remove(at: i)
                tries += 1
                _ = compare(word, String(keys), i, without: without, missing: missing)
                if samples.count == 3 || tries >= 48 { break }
            }
            collect(
                "Repeated key", "You sometimes tap once when two letters share a key.",
                evidence(guided?.repeatCount, guided?.repeatRuns, counts.repeats))
        }
        for (id, n) in (profile.readingVotes ?? [:]).sorted(by: { $0.key < $1.key }).prefix(48) {
            let parts = id.split(separator: ".")
            guard parts.count == 3, parts[0] == "v1", let previous = Int(parts[1]), let target = Int(parts[2]),
                previous >= 0, previous <= words.count, target > 0 && target <= words.count
            else { continue }
            let word = words[target - 1], prefix = previous == 0 ? "" : words[previous - 1] + " "
            var without = profile
            without.readingVotes?[id] = nil
            _ = compare(word, Composer.keys(for: word, hand: hand), nil, without: without, prefix: prefix)
            let context = previous == 0 ? "without a recorded previous word" : "after “\(words[previous-1])”"
            collect(
                "Word choice · " + prefix + word, "“\(word)” \(context)",
                "\(n) \(n == 1 ? "choice" : "choices")")
            if groups.count >= 24 { break }
        }
        return groups
    }
}

struct PersonalizationView: View {
    @ObservedObject var m: LabModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedHand: TypingHand?
    @State private var patterns: [ProfilePattern]?
    @State private var index = 0
    private var hand: TypingHand { selectedHand ?? m.settings.typingHand }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Learned patterns").font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(
                    !m.settings.useLearnedCorrections
                        ? "Assistance off"
                        : m.settings.activeProfile != nil && hand == m.settings.typingHand
                            ? "Assistance on" : "Preview only"
                ).caption()
                FieldMenu(title: "Preview hand", value: hand.rawValue + " hand", width: 132) {
                    ForEach(TypingHand.allCases, id: \.self) { side in
                        Button(side.rawValue + " hand") { selectedHand = side }
                    }
                }
            }
            if let patterns {
                if patterns.indices.contains(index) {
                    ProfileComparison(patterns: patterns, index: $index)
                } else {
                    let stats = m.settings.practiceCounts?[hand.rawValue] ?? PracticeCounts()
                    let count = stats.applying(to: m.settings.practiceProfiles?[hand.rawValue]).count
                    VStack(spacing: 9) {
                        Image(systemName: "keyboard").font(.title2).foregroundStyle(muted)
                        Text(count > 0 ? "No changes to preview" : "No learned patterns yet").font(.headline)
                        Text(
                            count > 0
                                ? "Your saved patterns made no difference in these examples."
                                : m.settings.learn
                                    ? "Practice with your \(hand.rawValue.lowercased()) hand to build a profile."
                                    : "Turn on Learn from Practice in Typing to start."
                        )
                        .caption()
                    }.frame(maxWidth: .infinity, minHeight: 270)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 270)
            }
            HStack {
                Text("Preview · Balanced corrections").caption()
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(Action(primary: true)).keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 606).foregroundStyle(ink).background(canvas)
            .onExitCommand { dismiss() }
            .task(id: hand) {
                index = 0
                patterns = nil
                let side = hand, settings = m.settings, folder = m.reportsFolder
                let items = await Task.detached(priority: .userInitiated) {
                    var history: PracticeLearning.Evidence?
                    if settings.practiceProfiles?[side.rawValue] != nil {
                        let runs = PracticeLearning.sessions(in: folder, after: settings.forgetPracticeBefore)
                        history = PracticeLearning.evidence(from: runs)[side.rawValue]
                    }
                    return ProfilePattern.patterns(settings: settings, hand: side, history: history)
                }.value
                if !Task.isCancelled { patterns = items }
            }
    }
}

struct ProfileComparison: View {
    let patterns: [ProfilePattern]
    @Binding var index: Int

    var body: some View {
        let pattern = patterns[index]
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 3) {
                    ForEach(patterns.indices, id: \.self) { i in
                        Button {
                            index = i
                        } label: {
                            Text(patterns[i].label).font(.system(size: 13, weight: .medium))
                                .padding(.horizontal, 10).frame(height: 29)
                                .background(
                                    index == i ? softFill : .clear, in: RoundedRectangle(cornerRadius: 7)
                                )
                                .foregroundStyle(index == i ? ink : muted)
                        }.buttonStyle(.plain).accessibilityAddTraits(index == i ? .isSelected : [])
                            .settingsTarget("profile-tab-\(i)")
                    }
                }.fixedSize()
                FieldMenu(title: "Learned pattern", value: pattern.label, width: 312) {
                    ForEach(patterns.indices, id: \.self) { i in
                        Button(patterns[i].label) { index = i }
                    }
                }
            }
            Divider()
            HStack(spacing: 10) {
                if let slip = pattern.slip {
                    HStack(spacing: 8) {
                        Text(slip.letter.uppercased()).mono(17).padding(.trailing, 8)
                        Text("Pressed").caption()
                        ShortcutKey(slip.pressed.uppercased())
                        Image(systemName: "arrow.right").caption()
                        Text("Expected").caption()
                        ShortcutKey(slip.expected.uppercased())
                    }.help(pattern.title).accessibilityElement(children: .ignore)
                        .accessibilityLabel(pattern.title)
                } else {
                    Text(pattern.title).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Text(pattern.evidence).caption().fixedSize().settingsTarget("profile-effect-\(index)")
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                GridRow {
                    Text("Example keys").frame(width: 228, alignment: .leading)
                    Text("Base model").frame(width: 150, alignment: .leading)
                    Text("With your profile").frame(width: 152, alignment: .leading)
                }.caption()
                ForEach(pattern.examples.indices, id: \.self) { i in
                    let sample = pattern.examples[i]
                    GridRow {
                        keys(sample)
                        choice(sample, personal: false)
                        choice(sample, personal: true)
                    }
                }
            }.padding(.top, 3)
            Divider()
            Label(
                pattern.changesSpace
                    ? "Space accepts the highlighted word" : "Extra suggestion only · Space stays the same",
                systemImage: pattern.changesSpace ? "space" : "plus.circle"
            ).caption()
        }.frame(minHeight: 270, alignment: .topLeading)
    }

    private func keys(_ entry: ProfileExample) -> some View {
        var sequence = Array(entry.raw)
        if let missing = entry.missing, let i = entry.highlight { sequence.insert(missing, at: i) }
        return HStack(spacing: 3) {
            ForEach(Array(sequence.enumerated()), id: \.offset) { i, key in
                let selected = i == entry.highlight
                let gap = selected && entry.missing != nil
                Text(String(key).uppercased()).mono(13).frame(maxWidth: 24, minHeight: 27)
                    .foregroundStyle(gap ? muted : selected ? canvas : ink)
                    .background(
                        gap ? Color.clear : selected ? ink : softFill, in: RoundedRectangle(cornerRadius: 5)
                    )
                    .overlay {
                        if gap {
                            RoundedRectangle(cornerRadius: 5).strokeBorder(
                                muted, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        }
                    }.accessibilityLabel((gap ? "Skipped " : "Pressed ") + String(key))
            }
        }.frame(width: 228, alignment: .leading)
    }

    private func choice(_ example: ProfileExample, personal: Bool) -> some View {
        let word = personal ? example.word : example.before[0]
        let typed = !personal && word == example.raw
        var text = AttributedString(word)
        if personal, let i = example.highlight, i < word.count {
            let letter = text.characters.index(text.startIndex, offsetBy: i)
            text[letter..<text.characters.index(after: letter)].underlineStyle = .single
        }
        return HStack(spacing: 4) {
            if personal && !example.changesSpace {
                Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
            }
            if typed {
                Image(systemName: "keyboard").font(.system(size: 14)).help("As typed · " + example.raw)
            } else {
                Text(text).font(.system(size: 14, weight: personal ? .semibold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }.padding(.horizontal, personal ? 9 : 0).frame(height: 27)
            .foregroundStyle(personal && example.changesSpace ? canvas : ink)
            .background(personal && example.changesSpace ? ink : .clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                if personal && !example.changesSpace { RoundedRectangle(cornerRadius: 6).strokeBorder(muted) }
            }
            .accessibilityLabel(
                (personal && !example.changesSpace ? "Extra suggestion " : "Space accepts ")
                    + (typed ? "as typed" : word))
    }
}
