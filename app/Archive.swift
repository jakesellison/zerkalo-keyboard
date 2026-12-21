import SwiftUI
import Charts

struct SavedTest: Identifiable {
    let url: URL
    let details: TestDetails
    let period: HistoryPeriod
    init(url: URL, details: TestDetails) {
        self.url = url
        self.details = details
        let date = Calendar.current.dateComponents([.year, .month], from: details.completedAt)
        period = HistoryPeriod(year: date.year, month: date.month)
    }
    var id: URL { url }
    var speed: Int? { Int(details.wpm) }
    var count: Int { details.passage.split(separator: " ").count }
    private struct Header: Decodable { let test: TestDetails }

    // New reports include key totals in the header. Derive them from the
    // old traces off the main thread, without rewriting saved reports.
    static func files(in folder: URL) -> [URL] {
        let children =
            (try? FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [
                    .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey,
                ])) ?? []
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
    static func newer(_ a: SavedTest, _ b: SavedTest) -> Bool {
        if a.details.completedAt == b.details.completedAt {
            return a.url.lastPathComponent > b.url.lastPathComponent
        }
        return a.details.completedAt > b.details.completedAt
    }
    static func header(_ url: URL) -> TestDetails? { decode(url, as: Header.self)?.test }
    static func summary(_ url: URL) -> SavedTest? {
        guard var details = header(url), !details.passage.isEmpty else { return nil }
        if details.keyScore == nil { details.keyScore = read(url)?.test?.keyScore }
        return SavedTest(url: url, details: details)
    }
    static func summaries(in folder: URL) -> [SavedTest] {
        files(in: folder).compactMap(summary).sorted(by: newer)
    }
    static func read(_ url: URL) -> Report? {
        guard
            let file = try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [
                .isRegularFileKey, .isSymbolicLinkKey,
            ]),
            file.isRegularFile == true, file.isSymbolicLink == false,
            var report = decode(url, as: Report.self), let test = report.test,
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
        return "\(delta>0 ? "+":"")\(delta) WPM vs. last run on this passage"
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
    @State private var period = HistoryPeriod.all
    @State private var page = 0
    @State private var revision = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 16) { contents }
            .task(id: revision) {
                guard let items = try? await m.historyIndex.refresh(in: m.reportsFolder),
                    !Task.isCancelled
                else { return }
                tests = items
                if let selected = m.savedDetail, !items.contains(where: { $0.id == selected.item.id }) {
                    m.savedDetail = nil
                }
                if !items.contains(where: { period.includes($0.period) }) { period = .all }
                recurring = nil
                let pattern = await m.historyIndex.recurring(in: items)
                if !Task.isCancelled { recurring = pattern }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
                _ in revision += 1
            }
    }
    @ViewBuilder private var contents: some View {
        if m.savedDetail == nil {
            HStack {
                Text("Save completed tests").fontWeight(.medium)
                Spacer()
                Toggle("Save completed tests", isOn: $m.saveTests).labelsHidden().toggleStyle(.switch)
                    .controlSize(.small).settingsTarget("switch-Save completed tests")
            }.help("Save guided keys, timings and suggestions on this Mac.")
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
        }
    }
    private func selectPeriod(_ next: HistoryPeriod) {
        period = next
        page = 0
    }
    private func score(_ label: String, _ percent: Double?) -> some View {
        VStack(spacing: 5) {
            Text(label).foregroundStyle(ink)
            if let percent, percent.isFinite {
                Capsule().fill(softFill).frame(width: 54, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule().fill(muted).frame(width: 54 * min(1, max(0, percent / 100)))
                    }.accessibilityHidden(true)
            }
        }
    }
    @ViewBuilder private func archive(_ tests: [SavedTest]) -> some View {
        let data = HistorySelection(tests, query: query, period: period, page: page)
        HStack(spacing: 10) {
            FieldMenu(title: "Date range", value: period.title, width: 125) {
                Button("All time") { selectPeriod(.all) }
                let years = Set(data.months.compactMap(\.year)).sorted(by: >)
                ForEach(years, id: \.self) { year in
                    Menu(String(year)) {
                        Button("All of " + String(year)) { selectPeriod(HistoryPeriod(year: year)) }
                        ForEach(data.months.filter { $0.year == year }, id: \.self) { month in
                            Button(month.title) { selectPeriod(month) }
                        }
                    }
                }
            }
            Text("\(data.rows.count) \(data.rows.count == 1 ? "test" : "tests")").caption()
            Spacer()
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(muted)
                TextField("Find a word or passage", text: $query).textFieldStyle(.plain)
                    .onChange(of: query) { _, _ in page = 0 }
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
        if data.samples.count >= 2 {
            ProgressHistory(data: data) { sample in
                if let item = sample.item { m.showSaved(item) } else { selectPeriod(sample.period) }
            }
        }
        if !data.rows.isEmpty {
            HStack {
                Text("Tests").font(.headline)
                Spacer()
                Pager(slice: data.page, page: $page)
            }.id("history-list")
        }
        if data.rows.isEmpty {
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
                ForEach(data.visible) { item in
                    Divider()
                    Button {
                        m.showSaved(item)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.details.passage).lineLimit(1).foregroundStyle(ink)
                                Text(
                                    item.details.completedAt,
                                    format: .dateTime.month(.abbreviated).day().year().hour().minute()
                                )
                                .caption().help("\(item.count) \(item.count == 1 ? "word" : "words")")
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Text(item.details.wpm).frame(width: 48).foregroundStyle(ink)
                            score(item.details.accuracy, Double(item.details.accuracy.dropLast())).frame(
                                width: 96)
                            score(item.details.keyScore?.label ?? "—", item.details.keyScore?.percent).frame(
                                width: 90
                            )
                            .help(item.details.keyScore?.help ?? "No guided keys recorded")
                            Image(systemName: "chevron.right").frame(width: 16)
                        }.monospacedDigit().padding(10).contentShape(Rectangle())
                    }.buttonStyle(QuietButton())
                }
            }
        }
        if data.page.pages > 1 {
            Pager(slice: data.page, page: $page, returnTo: "history-list").frame(
                maxWidth: .infinity, alignment: .trailing)
        }
        if let recurring, query.isEmpty, period == .all, data.page.number == 0 {
            let pattern = recurring.pattern
            HStack(spacing: 10) {
                Text(pattern.word).fontWeight(.semibold).lineLimit(1)
                Text(pattern.pressed.uppercased()).mono().foregroundStyle(coral)
                Image(systemName: "arrow.right").foregroundStyle(muted)
                Text(pattern.expected.uppercased()).mono()
                Text("in \(recurring.count) recent tests").caption()
                Spacer()
                Button("Practice \(pattern.expected.uppercased())") {
                    m.drill(pattern.expected, including: pattern.word)
                }.buttonStyle(Action())
            }.padding(.vertical, 4)
        }
    }
}

extension EnvironmentValues {
    @Entry var listScroll: ScrollViewProxy? = nil
}

struct Pager: View {
    let slice: PageSlice
    @Binding var page: Int
    var returnTo: String? = nil
    @Environment(\.listScroll) private var scroll
    private func select(_ next: Int) {
        page = next
        if let returnTo { scroll?.scrollTo(returnTo, anchor: .top) }
    }
    private func options(_ range: Range<Int>) -> some View {
        ForEach(range, id: \.self) { i in
            Button("Page \(i+1)") { select(i) }
        }
    }
    var body: some View {
        if slice.pages > 1 {
            HStack(spacing: 5) {
                step(-1, "Previous page")
                Menu {
                    if slice.pages <= 20 {
                        options(0..<slice.pages)
                    } else {
                        ForEach(0..<((slice.pages + 9) / 10), id: \.self) { group in
                            let first = group * 10
                            let end = min(slice.pages, first + 10)
                            Menu("Pages \(first+1)–\(end)") { options(first..<end) }
                        }
                    }
                } label: {
                    Text("\(slice.number + 1) of \(slice.pages)").monospacedDigit()
                }.menuStyle(.button).buttonStyle(.plain).accessibilityLabel("Go to page")
                step(1, "Next page")
            }.caption().onChange(of: slice.count) { _, _ in page = slice.number }
        }
    }
    private func step(_ n: Int, _ title: String) -> some View {
        let next = slice.number + n
        let enabled = (0..<slice.pages).contains(next)
        return Button {
            select(next)
        } label: {
            Image(systemName: n < 0 ? "chevron.left" : "chevron.right").frame(width: 28)
        }.buttonStyle(QuietButton()).disabled(!enabled).opacity(enabled ? 1 : 0.3)
            .help(title).accessibilityLabel(title)
    }
}

private struct ProgressHistory: View {
    let data: HistorySelection
    let open: (HistoryTrend) -> Void
    @AppStorage("accuracyTrend") private var accuracy = true
    @State private var hovered: URL?
    private func value(_ n: Double?, suffix: String = "%") -> String {
        n.map { $0.formatted(.number.precision(.fractionLength(0...1))) + suffix } ?? "—"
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
        let samples = data.samples.filter { accuracy || $0.speed != nil }
        let selected = samples.first { $0.id == hovered }
        HStack(spacing: 12) {
            FieldMenu(title: "History chart", value: accuracy ? "Accuracy" : "WPM", width: 115) {
                Picker("History chart", selection: $accuracy) {
                    Text("Accuracy").tag(true)
                    Text("WPM").tag(false)
                }.pickerStyle(.inline).labelsHidden()
            }
            if accuracy {
                legend("Keys" + (selected.map { "  " + value($0.keys) } ?? ""), dashed: false)
                legend("Words" + (selected.map { "  " + value($0.words) } ?? ""), dashed: true)
            } else if let selected {
                Text(value(selected.speed, suffix: " WPM")).caption()
            }
            Spacer()
            Text(selected?.title ?? data.scale).caption()
        }.lineLimit(1).onChange(of: accuracy) { _, _ in hovered = nil }
        if samples.count >= 2 {
            plot(samples)
        } else {
            Text("Complete two timed tests to compare speeds.").caption()
        }
    }
    private func plot(_ samples: [HistoryTrend]) -> some View {
        let points = samples.enumerated().map { index, sample in
            (
                x: index + 1, item: sample, words: sample.words,
                keys: sample.keys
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
                            .foregroundStyle(muted).symbol(.square).symbolSize(hovered == p.item.id ? 52 : 18)
                    }
                    if let keys = p.keys {
                        LineMark(
                            x: .value("Test", p.x), y: .value("Keys", keys), series: .value("Metric", "Keys")
                        )
                        .foregroundStyle(ink).lineStyle(StrokeStyle(lineWidth: 1.7))
                        PointMark(x: .value("Test", p.x), y: .value("Keys", keys))
                            .foregroundStyle(ink).symbolSize(hovered == p.item.id ? 55 : 22)
                    }
                } else if let speed = p.item.speed {
                    LineMark(x: .value("Test", p.x), y: .value("WPM", speed))
                        .foregroundStyle(muted).lineStyle(StrokeStyle(lineWidth: 1.5))
                    PointMark(x: .value("Test", p.x), y: .value("WPM", speed))
                        .foregroundStyle(ink).symbolSize(hovered == p.item.id ? 55 : 21)
                }
            }
        }
        .chartXScale(domain: 1...samples.count, range: .plotDimension(startPadding: 6, endPadding: 6))
        .chartYScale(domain: accuracy ? base...100 : 0...max(1, ceil(top * 1.1)))
        .chartXAxis {
            if samples.first?.item == nil {
                AxisMarks(values: [1, samples.count]) { value in
                    if let i = value.as(Int.self), samples.indices.contains(i - 1) {
                        AxisValueLabel(anchor: i == 1 ? .topLeading : .topTrailing) {
                            Text(samples[i - 1].title)
                        }
                    }
                }
            }
        }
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
                let sampleAt: (CGPoint) -> HistoryTrend? = { point in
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
                        case .active(let point): hovered = sampleAt(point)?.id
                        case .ended: hovered = nil
                        }
                    }
            }
        }
    }
}
