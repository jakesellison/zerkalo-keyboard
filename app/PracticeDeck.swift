import Foundation

struct PracticeSet {
    let text: String
    var mode: CollectionMode?
    var length = 2
    var ids = [Int]()
    var previousWPM: Int?
}

struct PracticeDeck {
    struct Pair {
        let mode: CollectionMode
        let lines: [String]
        let words: [Set<String>]
        let keys: [Set<Character>]
        init(mode: CollectionMode, line: Substring) {
            self.mode = mode
            lines = line.split(separator: "|").map(String.init)
            words = lines.map { Set($0.split(separator: " ").map(String.init)) }
            keys = lines.map { Set(Composer.keys(for: $0).filter { $0 != " " }) }
        }
    }
    static let pairs = CollectionMode.allCases.flatMap { mode in
        mode.text.split(separator: "\n").map { Pair(mode: mode, line: $0) }
    }
    static let lengths = [1, 2, 4]
    private static let vocabulary = Set(pairs.flatMap { $0.words.flatMap { $0 } })
    private var words = [String: Double]()
    private var keys = [Character: Double]()
    private var seen = [Int]()
    private(set) var mode = CollectionMode.adaptive
    private(set) var length = 2
    var focus: [String] {
        words.keys.filter { words[$0]! >= 1 && Self.vocabulary.contains($0) }.sorted {
            words[$0] == words[$1] ? $0 < $1 : words[$0]! > words[$1]!
        }.prefix(3).map { $0 }
    }

    static let rows = [Array("yuiop"), Array("hjkl;"), Array("nm,./")]
    static let leftRows = [Array("qwert"), Array("asdfg"), Array("zxcvb")]
    static func layout(_ hand: TypingHand) -> [[Character]] { hand == .left ? leftRows : rows }
    static let mirrors: [Character: Character] = {
        var pairs = [Character: Character]()
        for key in leftRows.joined() {
            let mirror = Composer.keys(for: String(key)).first!
            pairs[key] = mirror
            pairs[mirror] = key
        }
        return pairs
    }()
    // Both hands share one index for adaptive scores and drill words.
    static func physical(_ key: Character, hand: TypingHand) -> Character {
        hand.handles(key) ? key : (mirrors[key] ?? key)
    }
    static let targets: [Character: [String]] = {
        let extra =
            "zone zero size prize frozen amazing dozen puzzle zebra breeze lazy crazy freeze zoo next extra exact exit example excited expect explore taxi excel relax explain quiet quick question quite equal queen"
        let pool = vocabulary.union(extra.split(separator: " ").map(String.init))
        var groups = [Character: [String]]()
        for word in pool.sorted() where (3...8).contains(word.count) {
            let signature = Composer.keys(for: word)
            // Standalone drills start with no surrounding context. A short
            // word ending on a punctuation key can commit as punctuation.
            guard let last = signature.last, !",.;/".contains(last) else { continue }
            for key in Set(signature) { groups[key, default: []].append(word) }
        }
        return groups
    }()
    var focusKey: Character? { keys.max { $0.value < $1.value }?.key }

    func drill(_ key: Character, including word: String? = nil) -> PracticeSet {
        // Alternate literal and mirrored spellings when both are available.
        let index = Self.physical(key, hand: .right)
        let pool = Self.targets[index] ?? []
        var literal = pool.filter { $0.contains(key) }.shuffled()
        var mirrored = pool.filter { !$0.contains(key) }.shuffled()
        var sequence = [String]()
        if let word, Composer.keys(for: word.lowercased()).contains(index) {
            sequence.append(word.lowercased())
        }
        while sequence.count < 8 && (!literal.isEmpty || !mirrored.isEmpty) {
            let takeMirror = literal.isEmpty || (!mirrored.isEmpty && sequence.count % 2 == 0)
            let next = takeMirror ? mirrored.removeLast() : literal.removeLast()
            if !sequence.contains(next) { sequence.append(next) }
        }
        return PracticeSet(text: sequence.joined(separator: " "))
    }

    // Only read completed guided reports. Never use free typing, drafts,
    // personal dictionary entries or model guesses as exercise text.
    mutating func clearHistory() {
        words.removeAll(); keys.removeAll(); seen.removeAll(); sentences.removeAll()
    }
    mutating func restore(from folder: URL) {
        for url in SavedTest.files(in: folder).prefix(12).reversed() {
            guard let report = SavedTest.read(url), let test = report.test else { continue }
            learn(report.trials)
            let passage = " " + test.passage + " "
            remember(
                Self.pairs.indices.filter { i in
                    Self.pairs[i].lines.contains { passage.contains(" " + $0 + " ") }
                }, text: test.passage)
        }
    }

    mutating func learn(_ trials: [Trial]) {
        words = words.mapValues { $0 * 0.78 }.filter { $0.value > 0.2 }
        keys = keys.mapValues { $0 * 0.7 }.filter { $0.value > 0.2 }
        for trial in trials {
            guard let target = trial.target?.lowercased(), target.count > 1 else { continue }
            let analysis = trial.inputAnalysis
            let slipped = Set(analysis.slips)
            for key in slipped { keys[Self.physical(key, hand: .right), default: 0] += 1 }
            for key in analysis.hesitations { keys[Self.physical(key, hand: .right), default: 0] += 0.2 }
            let mistakes = (trial.finalHit == false ? 6.0 : 0) + (trial.firstHit == false ? 3.0 : 0)
            let edits = min(6.0, Double(trial.deleted) * 0.8) + Double(slipped.count)
            let weight = mistakes + edits + min(1.5, Double(analysis.hesitations.count) * 0.75)
            if weight > 0 { words[target, default: 0] += weight } else { words[target, default: 0] *= 0.25 }
        }
    }

    private var sentences = Set<String>()
    private mutating func remember(_ ids: [Int], text: String) {
        for id in ids {
            let pair = Self.pairs[id]
            sentences.formUnion(pair.lines.filter { text.contains($0) })
            if pair.lines.allSatisfy(sentences.contains) {
                seen.removeAll { $0 == id }
                seen.append(id)
            }
        }
    }
    mutating func accept(_ selection: PracticeSet) {
        guard let mode = selection.mode else { return }
        self.mode = mode
        length = selection.length
        remember(selection.ids, text: selection.text)
    }

    func draw(_ requested: CollectionMode? = nil, length requestedLength: Int? = nil) -> PracticeSet {
        let mode = requested ?? self.mode
        let length = requestedLength ?? self.length
        let pool = Self.pairs.indices.filter {
            mode == .adaptive || mode == .mix || Self.pairs[$0].mode == mode
        }
        var ids = [Int](), lines = [String]()
        while lines.count < length {
            let available = pool.filter { !ids.contains($0) }
            let fresh = available.filter {
                !seen.contains($0)
                    && (length == 1 || Self.pairs[$0].lines.allSatisfy { !sentences.contains($0) })
            }
            // Once the pool is exhausted, draw from the least recent half.
            let rotated = available.filter { !seen.contains($0) } + seen.filter { available.contains($0) }
            let choices = fresh.isEmpty ? Array(rotated.prefix(pool.count / 2)) : fresh
            var bestScore = -1.0
            var bestID = choices[0], bestLines = [String]()
            for id in choices.shuffled() {
                let pair = Self.pairs[id]
                let subsets =
                    length == 1
                    ? [[0], [1]].shuffled().filter { fresh.isEmpty || !sentences.contains(pair.lines[$0[0]]) }
                    : [[0, 1]]
                for subset in subsets {
                    var score = Double.random(in: 0..<0.5)
                    if mode == .adaptive && ids.isEmpty {
                        let vocabulary = subset.reduce(into: Set<String>()) { $0.formUnion(pair.words[$1]) }
                        let physical = subset.reduce(into: Set<Character>()) { $0.formUnion(pair.keys[$1]) }
                        score += vocabulary.compactMap { words[$0] }.sorted(by: >).prefix(2).reduce(0, +)
                        score += min(1.5, physical.compactMap { keys[$0] }.reduce(0, +) * 0.12)
                    }
                    if score > bestScore {
                        bestScore = score; bestID = id; bestLines = subset.map { pair.lines[$0] }
                    }
                }
            }
            ids.append(bestID); lines += bestLines
        }
        return PracticeSet(text: lines.joined(separator: " "), mode: mode, length: length, ids: ids)
    }
}
