import SwiftUI

// Examples are generated from the common dictionary, never from typed passages.
// Compare the same one-handed input twice on an isolated decoder. No profile
// changes, next-word requests or shared Practice state escape this preview.
struct ProfileExample: Equatable {
    let word: String
    let prefix: String
    let raw: String
    let highlight: Int?
    let missing: Character?
    let before: [String]
    let after: [String]
    let evidence: String
    var changesSpace: Bool { before.first != after.first }

    static func examples(settings: Settings, hand: TypingHand, history: PracticeLearning.Evidence? = nil)
        -> [ProfileExample]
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
        var samples = [ProfileExample]()
        func evidence(_ n: Int?, _ runs: Int?, _ more: Int?) -> String {
            let total = (n ?? 0) + (more ?? 0)
            guard total > 0 else { return "Learned in Practice" }
            if let runs, (more ?? 0) == 0 { return "\(total) slips in \(runs) tests" }
            return "\(total) practice examples"
        }
        func compare(
            _ word: String, _ raw: String, _ i: Int?, _ info: String, missing: Character? = nil,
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
            samples.append(
                ProfileExample(
                    word: word, prefix: prefix, raw: raw, highlight: i, missing: missing,
                    before: Array(before.prefix(2)), after: Array(after.prefix(2)), evidence: info))
            return true
        }
        let common = words.prefix(3000).filter { (4...9).contains($0.count) }
        for pair in profile.substitutions.keys.sorted(by: {
            let a = profile.substitutions[$0] ?? 0, b = profile.substitutions[$1] ?? 0
            return a == b ? $0 < $1 : a > b
        }) {
            guard pair.count == 2, let letter = pair.first, let pressed = pair.last else { continue }
            let names: [Character: String] = [",": "Comma", ";": "Semicolon", ".": "Period", "/": "Slash"]
            let info =
                "\(names[pressed] ?? pressed.uppercased()) for \(letter.uppercased()) · "
                + evidence(guided?.counts[pair], guided?.runs[pair], counts.substitutions[pair])
            var tries = 0
            for word in common where word.contains(letter) {
                guard let i = Array(word).firstIndex(of: letter) else { continue }
                var keys = Array(Composer.keys(for: word, hand: hand))
                keys[i] = pressed
                tries += 1
                if compare(word, String(keys), i, info) || tries >= 24 { break }
            }
        }
        for (raw, word) in profile.omissions.sorted(by: { $0.key < $1.key }) {
            var info = "Skipped first key"
            if let n = guided?.skipped[raw], let attempts = guided?.attempts[word] {
                info = "Skipped first key · \(n) of \(attempts) attempts"
            }
            _ = compare(word, raw, 0, info, missing: Composer.keys(for: word, hand: hand).first)
        }
        if profile.missedRepeats {
            let info = "Repeated key · " + evidence(guided?.repeatCount, guided?.repeatRuns, counts.repeats)
            var tries = 0
            for word in common {
                var keys = Array(Composer.keys(for: word, hand: hand))
                guard let i = keys.indices.dropFirst().first(where: { keys[$0] == keys[$0 - 1] }) else {
                    continue
                }
                let missing = keys.remove(at: i)
                tries += 1
                if compare(word, String(keys), i, info, missing: missing) || tries >= 32 { break }
            }
        }
        for (id, n) in (profile.readingVotes ?? [:]).sorted(by: { $0.key < $1.key }).prefix(48) {
            let parts = id.split(separator: ".")
            guard parts.count == 3, parts[0] == "v1", let previous = Int(parts[1]), let target = Int(parts[2]),
                previous >= 0, previous <= words.count, target > 0 && target <= words.count
            else { continue }
            let word = words[target - 1], prefix = previous == 0 ? "" : words[previous - 1] + " "
            _ = compare(
                word, Composer.keys(for: word, hand: hand), nil, "\(n) explicit choices", prefix: prefix)
            if samples.count >= 24 { break }
        }
        return samples
    }
}

struct PersonalizationView: View {
    @ObservedObject var m: LabModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedHand: TypingHand?
    @State private var examples: [ProfileExample]?
    @State private var index = 0
    private var hand: TypingHand { selectedHand ?? m.settings.typingHand }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Personalization preview").font(.system(size: 15, weight: .semibold))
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
            if let examples {
                if examples.indices.contains(index) {
                    ProfileComparison(examples: examples, index: $index)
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
                    }.frame(maxWidth: .infinity, minHeight: 200)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 200)
            }
            HStack {
                Text("Example words · Balanced corrections").caption()
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(Action(primary: true)).keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 566).foregroundStyle(ink).background(canvas)
            .onExitCommand { dismiss() }
            .task(id: hand) {
                index = 0
                examples = nil
                let side = hand, settings = m.settings, folder = m.reportsFolder
                let items = await Task.detached(priority: .userInitiated) {
                    var history: PracticeLearning.Evidence?
                    if settings.practiceProfiles?[side.rawValue] != nil {
                        let runs = PracticeLearning.sessions(in: folder, after: settings.forgetPracticeBefore)
                        history = PracticeLearning.evidence(from: runs)[side.rawValue]
                    }
                    return ProfileExample.examples(settings: settings, hand: side, history: history)
                }.value
                if !Task.isCancelled { examples = items }
            }
    }
}

struct ProfileComparison: View {
    let examples: [ProfileExample]
    @Binding var index: Int
    var body: some View {
        let entry = examples[index]
        VStack(alignment: .leading, spacing: 12) {
            if examples.count <= 5 {
                HStack(spacing: 4) {
                    ForEach(examples.indices, id: \.self) { i in
                        Button {
                            index = i
                        } label: {
                            Text(examples[i].word).lineLimit(1).padding(.horizontal, 10).frame(height: 28)
                                .background(
                                    index == i ? softFill : .clear, in: RoundedRectangle(cornerRadius: 7)
                                )
                                .foregroundStyle(index == i ? ink : muted)
                        }.buttonStyle(.plain).accessibilityAddTraits(i == index ? .isSelected : [])
                            .settingsTarget("profile-tab-\(i)")
                    }
                }
            } else {
                FieldMenu(title: "Example", value: entry.word) {
                    ForEach(examples.indices, id: \.self) { i in
                        Button(examples[i].prefix + examples[i].word) { index = i }
                    }
                }
            }
            Divider()
            HStack(spacing: 5) {
                if !entry.prefix.isEmpty { Text(entry.prefix).caption() }
                let keys = Array(entry.raw)
                ForEach(0..<(keys.count + (entry.missing == nil ? 0 : 1)), id: \.self) { i in
                    let selected = entry.highlight == i
                    let gap = selected && entry.missing != nil
                    let offset = entry.missing != nil && i > (entry.highlight ?? 0) ? 1 : 0
                    let key = gap ? entry.missing! : keys[i - offset]
                    Text(String(key).uppercased()).mono(16).frame(maxWidth: 34, minHeight: 35)
                        .foregroundStyle(gap ? muted : selected ? canvas : ink)
                        .background(
                            gap ? Color.clear : selected ? ink : softFill, in: RoundedRectangle(cornerRadius: 7)
                        )
                        .overlay {
                            if gap {
                                RoundedRectangle(cornerRadius: 7).strokeBorder(
                                    muted, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            }
                        }.accessibilityLabel((gap ? "Skipped " : "Pressed ") + String(key))
                }
            }.frame(maxWidth: .infinity).padding(.vertical, 7)
            HStack(spacing: 0) {
                options("Base model", entry.before, entry)
                Divider().frame(height: 54)
                options("With your profile", entry.after, entry)
            }.padding(.bottom, 5)
            Divider()
            HStack {
                Text(entry.changesSpace ? "Changes what Space accepts" : "Adds a choice").settingsTarget(
                    "profile-effect-\(index)")
                Spacer()
                Text(entry.evidence)
            }.caption()
        }
    }
    private func options(_ title: String, _ words: [String], _ entry: ProfileExample) -> some View {
        VStack(spacing: 8) {
            Text(title).caption()
            HStack(spacing: 4) {
                ForEach(words.indices, id: \.self) { i in
                    let label = words[i] == entry.raw ? "As typed" : words[i]
                    HStack(spacing: 6) {
                        Text(label).lineLimit(1).minimumScaleFactor(0.8)
                        if i == 0 { Image(systemName: "space").font(.system(size: 11)) }
                    }.font(.system(size: 13, weight: .medium)).padding(.horizontal, 9).frame(height: 29)
                        .foregroundStyle(i == 0 ? canvas : ink)
                        .background(i == 0 ? ink : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .overlay {
                            if i != 0 && !entry.changesSpace && words[i] == entry.word {
                                RoundedRectangle(cornerRadius: 7).strokeBorder(muted)
                            }
                        }.accessibilityLabel((i == 0 ? "Space accepts " : "Alternative ") + label)
                }
            }
        }.frame(maxWidth: .infinity)
    }
}
