import SwiftUI
import Charts

struct SavedTest: Identifiable {
    let url: URL
    let details: TestDetails
    var id: URL { url }
    var speed: Int? { Int(details.wpm) }
    var count: Int { details.passage.split(separator: " ").count }
    private struct Header: Decodable { let test: TestDetails }

    // New reports include key totals in the header. Derive them from the
    // old traces off the main thread, without rewriting saved reports.
    static func files(in folder: URL) -> [URL] {
        let children =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])) ?? []
        return children.filter { url in
            guard url.lastPathComponent.hasPrefix("Zerkalo-20"), url.pathExtension == "json",
                let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            else { return false }
            return info.isRegularFile == true && info.isSymbolicLink != true
        }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    private static func decode<T: Decodable>(_ url: URL, as type: T.Type) -> T? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }
    static func summaries(in folder: URL) -> [SavedTest] {
        files(in: folder).compactMap { url -> SavedTest? in
            guard let header = decode(url, as: Header.self), !header.test.passage.isEmpty else { return nil }
            var details = header.test
            if details.keyScore == nil { details.keyScore = read(url)?.test?.keyScore }
            return SavedTest(url: url, details: details)
        }.sorted { $0.details.completedAt > $1.details.completedAt }
    }
    static func read(_ url: URL) -> Report? {
        guard var report = decode(url, as: Report.self), let test = report.test,
            !report.trials.isEmpty, report.trials.count == test.passage.split(separator: " ").count
        else { return nil }
        if test.keyScore == nil {
            let inputs = Dictionary(grouping: report.inputs ?? [], by: \.word)
            for i in report.trials.indices {
                let hand = report.trials[i].hand ?? .right
                report.trials[i].offHandKeys =
                    inputs[i + 1, default: []].filter {
                        $0.key.count == 1 && hand.other.letters.contains($0.key.lowercased())
                    }.count
            }
            report.test?.keyScore = LabResults(trials: report.trials).keyScore
        }
        return report
    }
    func comparison(in tests: [SavedTest]) -> String? {
        guard let speed,
            let previous = tests.first(where: {
                $0.details.completedAt < details.completedAt && $0.details.passage == details.passage
                    && $0.speed != nil
            })?.speed
        else { return nil }
        let delta = speed - previous
        if delta == 0 { return "Same speed as your last run on this passage" }
        return "\(delta>0 ? "+":"")\(delta) WPM since your last run on this passage"
    }
}

struct RecurringSlip {
    struct Pattern: Hashable {
        let word: String
        let pressed: String
        let expected: Character
    }
    let pattern: Pattern
    let count: Int

    static func mostFrequent(in tests: [SavedTest]) -> Self? {
        var counts = [Pattern: Int]()
        var order = [Pattern]()
        // A retry within the same test counts once, even after many deletions.
        for item in tests.prefix(12) {
            guard let report = SavedTest.read(item.url) else { continue }
            var seen = Set<Pattern>()
            for trial in report.trials {
                guard let word = trial.target else { continue }
                let mistakes = trial.inputAnalysis.mistakes
                for position in mistakes.keys.sorted() {
                    guard let expected = mistakes[position] else { continue }
                    let pattern = Pattern(
                        word: word, pressed: trial.steps[position].key.lowercased(), expected: expected)
                    if seen.insert(pattern).inserted {
                        if counts[pattern] == nil { order.append(pattern) }
                        counts[pattern, default: 0] += 1
                    }
                }
            }
        }
        guard let winner = order.max(by: { counts[$0, default: 0] < counts[$1, default: 0] }),
            let count = counts[winner], count >= 2
        else { return nil }
        return Self(pattern: winner, count: count)
    }
}

struct SavedDetail {
    let item: SavedTest
    let stats: LabResults
    let test: TestDetails
}

struct ArchivePage: View {
    @ObservedObject var m: LabModel
    @State private var tests: [SavedTest]?
    @State private var query = ""
    @State private var recurring: RecurringSlip?
    var body: some View {
        if m.savedDetail == nil {
            toggle(
                "Save completed tests", "Keep guided practice keys, timing and suggestions on this Mac.",
                $m.saveTests
            )
            .padding(.vertical, 8)
            Divider()
        }
        if let item = m.savedDetail {
            HStack {
                Button {
                    m.savedDetail = nil
                } label: {
                    Label("All tests", systemImage: "chevron.left")
                }.buttonStyle(QuietButton())
                Spacer()
                Text(item.test.completedAt.formatted(date: .abbreviated, time: .shortened)).caption()
                Button {
                    m.retrySaved(item)
                } label: {
                    Label("Try again", systemImage: "arrow.clockwise")
                }.buttonStyle(Action(primary: true))
            }
            Text(item.test.passage).font(.system(size: 15)).lineSpacing(4).textSelection(.enabled)
            if let comparison = item.item.comparison(in: tests ?? []) {
                Text(comparison).caption()
            }
            ResultContent(m: m, stats: item.stats, session: false)
        } else if let tests {
            if tests.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "clock.arrow.circlepath").font(.title)
                    Text("No saved tests yet").font(.headline)
                    if m.saveTests {
                        Button("Open Practice") { m.page = .practice }.buttonStyle(Action(primary: true))
                    } else {
                        Text("Turn on saving to review future tests here.").caption()
                    }
                }.padding(.vertical, 80).frame(maxWidth: .infinity)
            } else {
                archive(tests)
            }
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, 70)
                .task {
                    let folder = m.reportsFolder
                    let (history, slip) = await Task.detached(priority: .userInitiated) {
                        let entries = SavedTest.summaries(in: folder)
                        return (entries, RecurringSlip.mostFrequent(in: entries))
                    }.value
                    recurring = slip
                    tests = history
                }
        }
    }
    @ViewBuilder private func archive(_ tests: [SavedTest]) -> some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows =
            term.isEmpty ? tests : tests.filter { $0.details.passage.localizedCaseInsensitiveContains(term) }
        HStack(spacing: 10) {
            Text("\(rows.count) saved \(rows.count==1 ? "test":"tests")").font(.headline)
            Spacer()
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(muted)
                TextField("Find a word or passage", text: $query).textFieldStyle(.plain)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal, 10).frame(width: 226, height: 30).background(
                softFill, in: RoundedRectangle(cornerRadius: 7))
        }
        if rows.count >= 2 { ProgressHistory(rows: rows, open: m.showSaved) }
        if let recurring, term.isEmpty {
            let pattern = recurring.pattern
            HStack(spacing: 10) {
                Text(pattern.word).fontWeight(.semibold).lineLimit(1)
                Text(pattern.pressed.uppercased()).mono().foregroundStyle(coral)
                Image(systemName: "arrow.right").foregroundStyle(muted)
                Text(pattern.expected.uppercased()).mono()
                Text("in \(recurring.count) tests").caption()
                Spacer()
                Button("Practice \(pattern.expected.uppercased())") {
                    m.drill(pattern.expected, including: pattern.word)
                }.buttonStyle(Action())
            }.padding(.vertical, 4)
        }
        if rows.isEmpty {
            Text("No matching passages").foregroundStyle(muted).frame(maxWidth: .infinity).padding(
                .vertical, 45)
        } else {
            HStack {
                Text("Passage"); Spacer(); Text("WPM").frame(width: 48)
                Text("Word accuracy").frame(width: 96)
                Text("Key accuracy").frame(width: 90)
                Color.clear.frame(width: 16, height: 1)
            }.caption().padding(.horizontal, 10)
            LazyVStack(spacing: 2) {
                ForEach(rows) { item in
                    Divider()
                    Button {
                        m.showSaved(item)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.details.passage).lineLimit(1).foregroundStyle(ink)
                                Text(
                                    item.details.completedAt.formatted(date: .abbreviated, time: .shortened)
                                        + "   ·   \(item.count) \(item.count==1 ? "word":"words")"
                                ).caption()
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Text(item.details.wpm).frame(width: 48).foregroundStyle(ink)
                            Text(item.details.accuracy).frame(width: 96).foregroundStyle(ink)
                            Text(item.details.keyScore?.label ?? "—").frame(width: 90).foregroundStyle(ink)
                                .help(item.details.keyScore?.help ?? "No guided keys recorded")
                            Image(systemName: "chevron.right").frame(width: 16)
                        }.monospacedDigit().padding(10).contentShape(Rectangle())
                    }.buttonStyle(QuietButton())
                }
            }
        }
    }
}

private struct ProgressHistory: View {
    let rows: [SavedTest]
    let open: (SavedTest) -> Void
    @AppStorage("accuracyTrend") private var accuracy = true
    @State private var hovered: URL?
    private var recent: [SavedTest] {
        Array(rows.lazy.filter { accuracy || $0.speed != nil }.prefix(20).reversed())
    }
    private func legend(_ label: String, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            Path { path in
                path.move(to: .init(x: 0, y: 4))
                path.addLine(to: .init(x: 18, y: 4))
            }.stroke(dashed ? muted : ink, style: StrokeStyle(lineWidth: 1.7, dash: dashed ? [4, 3] : []))
                .frame(width: 18, height: 8)
            Text(label).caption().monospacedDigit()
        }
    }
    var body: some View {
        let samples = recent
        let selected = samples.first { $0.url == hovered }
        HStack(spacing: 14) {
            FieldMenu(title: "History chart", value: accuracy ? "Accuracy" : "WPM", width: 122) {
                Picker("History chart", selection: $accuracy) {
                    Text("Accuracy").tag(true)
                    Text("WPM").tag(false)
                }.pickerStyle(.inline).labelsHidden()
            }
            if accuracy {
                legend(
                    "Keys" + (selected.map { "  " + ($0.details.keyScore?.label ?? "—") } ?? ""), dashed: false)
                legend("Words" + (selected.map { "  " + $0.details.accuracy } ?? ""), dashed: true)
            } else if let best = rows.compactMap(\.speed).max() {
                Text("Best  \(best) WPM").caption()
            }
            Spacer()
            if let item = selected {
                Text(
                    item.details.completedAt.formatted(date: .abbreviated, time: .shortened)
                        + (accuracy ? "" : "  ·  \(item.details.wpm) WPM")
                ).caption()
            } else {
                Text("Last \(samples.count) tests").caption()
            }
        }.lineLimit(1).onChange(of: accuracy) { _, _ in hovered = nil }
        if samples.count >= 2 {
            plot(samples)
        } else {
            Text("Complete two timed tests to compare speeds.").caption()
        }
    }
    private func plot(_ samples: [SavedTest]) -> some View {
        let points = samples.enumerated().map { index, sample in
            (
                x: index + 1, item: sample, words: Double(sample.details.accuracy.dropLast()),
                keys: sample.details.keyScore?.percent
            )
        }
        let lowest = points.flatMap { [$0.keys, $0.words] }.compactMap { $0 }.min() ?? 0
        let base = max(0, min(90, floor((lowest - 2) / 5) * 5))
        let top = Double(samples.compactMap(\.speed).max() ?? 0)
        return Chart {
            ForEach(points, id: \.x) { p in
                if accuracy {
                    if let words = p.words {
                        LineMark(
                            x: .value("Test", p.x), y: .value("Words", words), series: .value("Metric", "Words")
                        )
                        .foregroundStyle(muted).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        PointMark(x: .value("Test", p.x), y: .value("Words", words))
                            .foregroundStyle(muted).symbol(.square).symbolSize(hovered == p.item.url ? 52 : 18)
                    }
                    if let keys = p.keys {
                        LineMark(
                            x: .value("Test", p.x), y: .value("Keys", keys), series: .value("Metric", "Keys")
                        )
                        .foregroundStyle(ink).lineStyle(StrokeStyle(lineWidth: 1.7))
                        PointMark(x: .value("Test", p.x), y: .value("Keys", keys))
                            .foregroundStyle(ink).symbolSize(hovered == p.item.url ? 55 : 22)
                    }
                } else if let speed = p.item.speed {
                    LineMark(x: .value("Test", p.x), y: .value("WPM", speed))
                        .foregroundStyle(muted).lineStyle(StrokeStyle(lineWidth: 1.5))
                    PointMark(x: .value("Test", p.x), y: .value("WPM", speed))
                        .foregroundStyle(ink).symbolSize(hovered == p.item.url ? 55 : 21)
                }
            }
        }
        .chartXScale(domain: 1...samples.count, range: .plotDimension(startPadding: 6, endPadding: 6))
        .chartYScale(domain: accuracy ? base...100 : 0...max(1, ceil(top * 1.1)))
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(
                            number.formatted(.number.precision(.fractionLength(0...1))) + (accuracy ? "%" : ""))
                    }
                }
            }
        }
        .frame(height: 112)
        .chartOverlay { proxy in
            GeometryReader { geo in
                let sampleAt: (CGPoint) -> SavedTest? = { point in
                    guard let plot = proxy.plotFrame, geo[plot].contains(point),
                        let i: Double = proxy.value(atX: point.x - geo[plot].minX),
                        samples.indices.contains(Int(i.rounded()) - 1)
                    else { return nil }
                    return samples[Int(i.rounded()) - 1]
                }
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onTapGesture { point in
                        if let item = sampleAt(point) { hovered = nil; open(item) }
                    }.onContinuousHover { phase in
                        switch phase {
                        case .active(let point): hovered = sampleAt(point)?.url
                        case .ended: hovered = nil
                        }
                    }
            }
        }
    }
}
