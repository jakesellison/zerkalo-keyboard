import Foundation

// Keep only headers in memory. Finder remains the source of truth and no
// second copy of a person's history survives quitting or removing a report.
actor HistoryIndex {
    private struct Entry {
        let modified: Date
        let size: Int
        let item: SavedTest?
    }
    private var entries = [URL: Entry]()
    #if LAB_TEST
        private(set) var decoded = 0
    #endif

    func refresh(in folder: URL) throws -> [SavedTest] {
        var fresh = [URL: Entry]()
        for url in SavedTest.files(in: folder) {
            try Task.checkCancellation()
            guard
                let attributes = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                let modified = attributes.contentModificationDate, let size = attributes.fileSize
            else { continue }
            if let cached = entries[url], cached.modified == modified, cached.size == size {
                fresh[url] = cached
            } else {
                #if LAB_TEST
                    decoded += 1
                #endif
                fresh[url] = Entry(modified: modified, size: size, item: SavedTest.summary(url))
            }
        }
        entries = fresh
        return fresh.values.compactMap(\.item).sorted(by: SavedTest.newer)
    }

    func recurring(in tests: [SavedTest]) -> RecurringSlip? {
        RecurringSlip.mostFrequent(in: tests)
    }
}

struct PageSlice {
    let count: Int
    let size: Int
    let number: Int
    var pages: Int { max(1, (count + size - 1) / size) }
    var indices: Range<Int> { number * size..<min(count, (number + 1) * size) }
    init(_ count: Int, page: Int, size: Int = 12) {
        self.count = count
        self.size = size
        number = min(max(0, page), max(0, count - 1) / size)
    }
}

struct HistoryPeriod: Hashable {
    var year: Int?
    var month: Int?
    static let all = HistoryPeriod()
    var title: String {
        guard let year else { return "All time" }
        guard let month else { return String(year) }
        return Calendar.current.shortMonthSymbols[month - 1] + " " + String(year)
    }
    func includes(_ other: HistoryPeriod) -> Bool {
        (year == nil || year == other.year) && (month == nil || month == other.month)
    }
}

struct HistoryTrend: Identifiable {
    let period: HistoryPeriod
    let tests: [SavedTest]
    var id: URL { tests[0].id }
    var item: SavedTest? { period == .all ? tests.first : nil }
    var title: String {
        item?.details.completedAt.formatted(date: .abbreviated, time: .shortened) ?? period.title
    }
    let words: Double?
    let keys: Double?
    let speed: Double?

    init(period: HistoryPeriod, tests: [SavedTest]) {
        self.period = period
        self.tests = tests
        // Cache per-test means before drawing so hover never scans the archive.
        func mean(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        words = mean(tests.compactMap { Double($0.details.accuracy.dropLast()) })
        keys = mean(tests.compactMap { $0.details.keyScore?.percent })
        speed = mean(tests.compactMap { $0.speed.map(Double.init) })
    }
}

struct HistorySelection {
    let rows: [SavedTest]
    let months: [HistoryPeriod]
    let page: PageSlice
    let samples: [HistoryTrend]
    let scale: String
    var visible: ArraySlice<SavedTest> { rows[page.indices] }

    init(_ all: [SavedTest], query: String, period: HistoryPeriod, page requested: Int) {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<HistoryPeriod>()
        months = all.compactMap { seen.insert($0.period).inserted ? $0.period : nil }
        rows = all.filter {
            period.includes($0.period)
                && (term.isEmpty || $0.details.passage.localizedCaseInsensitiveContains(term))
        }
        page = PageSlice(rows.count, page: requested)
        let span = Set(rows.map(\.period)).count
        if rows.count > page.size && span > 1 {
            let yearly = span > 24
            let groups = Dictionary(grouping: rows) { yearly ? HistoryPeriod(year: $0.period.year) : $0.period }
            samples = groups.map { HistoryTrend(period: $0.key, tests: $0.value) }
                .sorted { $0.tests[0].details.completedAt < $1.tests[0].details.completedAt }
            scale = yearly ? "Yearly averages" : "Monthly averages"
        } else {
            samples = rows[page.indices].reversed().map { HistoryTrend(period: .all, tests: [$0]) }
            scale = page.pages > 1 ? "This page" : "Individual tests"
        }
    }
}
