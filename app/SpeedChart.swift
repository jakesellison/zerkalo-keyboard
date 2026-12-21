import SwiftUI

// Cumulative rates sampled at word boundaries. Typing time already excludes pauses.
// A prediction contributes its accepted text even if a single key produced it.
struct SpeedSample: Identifiable {
    let trial: Trial
    var id: UUID { trial.id }
    let seconds: Double
    let wpm: Double
    let raw: Double

    static func series(_ trials: [Trial]) -> [SpeedSample] {
        var seconds = 0.0, all = 0, correct = 0
        return trials.map { trial in
            seconds += trial.duration
            let characters = trial.chosen.count + 1
            all += characters
            if trial.finalHit != false { correct += characters }
            let factor = 12 / max(1, seconds)
            return SpeedSample(
                trial: trial, seconds: seconds, wpm: Double(correct) * factor, raw: Double(all) * factor)
        }
    }
    static func time(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct SpeedChart: View {
    let samples: [SpeedSample]
    let session: Bool
    let inspect: (Trial) -> Void
    var compact: Bool { session || samples.count > 40 }
    @State private var hover: UUID?
    private var showRaw: Bool { samples.contains { $0.trial.finalHit == false } }
    private var active: SpeedSample? { samples.first { $0.id == hover } }
    private var duration: Double { max(1, samples.last?.seconds ?? 0) }
    private var ceiling: Double {
        let peak = samples.map(\.raw).max() ?? 0
        let tick = peak > 100 ? 20.0 : peak > 30 ? 10.0 : 5.0
        return max(tick * 4, ceil(peak / (tick * 4)) * tick * 4)
    }
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                legend("WPM", raw: false)
                if showRaw { legend("Raw", raw: true) }
                Spacer()
                if let sample = active {
                    Text(detail(sample)).lineLimit(1).monospacedDigit().foregroundStyle(ink)
                } else {
                    let missed = samples.filter { $0.trial.finalHit == false }.count
                    if missed > 0 {
                        Label("\(missed) missed", systemImage: "xmark").foregroundStyle(coral)
                    } else {
                        Text("\(samples.count) words")
                    }
                }
            }.caption().frame(height: 20)
            GeometryReader { geo in
                let plot = CGRect(x: 34, y: 10, width: geo.size.width - 53, height: geo.size.height - 38)
                let top = ceiling
                let end = duration
                let points = samples.map { s in
                    CGPoint(
                        x: plot.minX + plot.width * s.seconds / end, y: plot.maxY - plot.height * s.wpm / top)
                }
                ZStack(alignment: .topLeading) {
                    Canvas { context, size in
                        for i in 0...4 {
                            let y = plot.maxY - plot.height * Double(i) / 4
                            var grid = Path()
                            grid.move(to: CGPoint(x: plot.minX, y: y))
                            grid.addLine(to: CGPoint(x: plot.maxX, y: y))
                            context.stroke(grid, with: .color(line), lineWidth: 1)
                            let label = Text("\(Int(top*Double(i)/4))").font(.system(size: 11)).foregroundColor(
                                muted)
                            context.draw(label, at: CGPoint(x: plot.minX - 10, y: y), anchor: .trailing)
                        }
                        let intervals = min(5, max(1, Int(end / 2)))
                        for i in 0...intervals {
                            let ratio = Double(i) / Double(intervals)
                            let label = Text(SpeedSample.time(end * ratio)).font(.system(size: 11))
                                .foregroundColor(muted)
                            context.draw(
                                label, at: CGPoint(x: plot.minX + ratio * plot.width, y: plot.maxY + 16))
                        }
                        var rawPath = Path(), path = Path()
                        path.move(to: CGPoint(x: plot.minX, y: plot.maxY))
                        rawPath.move(to: CGPoint(x: plot.minX, y: plot.maxY))
                        for (index, p) in points.enumerated() {
                            rawPath.addLine(
                                to: CGPoint(x: p.x, y: plot.maxY - plot.height * samples[index].raw / top))
                            path.addLine(to: p)
                        }
                        if showRaw {
                            context.stroke(
                                rawPath, with: .color(muted),
                                style: StrokeStyle(lineWidth: 1.4, lineJoin: .round, dash: [4, 4]))
                        }
                        context.stroke(
                            path, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                        // Dense charts keep every sample for inspection without
                        // drawing hundreds of overlapping markers or labels.
                        var occupied = [CGRect]()
                        var labelCount = 0
                        for (index, p) in points.enumerated() {
                            let sample = samples[index]
                            if compact && sample.id != hover { continue }
                            let missed = sample.trial.finalHit == false
                            if sample.id == hover {
                                var guide = Path()
                                guide.move(to: CGPoint(x: p.x, y: plot.minY))
                                guide.addLine(to: CGPoint(x: p.x, y: plot.maxY))
                                context.stroke(guide, with: .color(muted.opacity(0.6)), lineWidth: 1)
                            }
                            let radius: CGFloat = sample.id == hover ? 5 : missed ? 6 : 2.6
                            context.fill(
                                Path(
                                    ellipseIn: CGRect(
                                        x: p.x - radius, y: p.y - radius, width: 2 * radius, height: 2 * radius)
                                ), with: .color(missed ? canvas : ink))
                            if missed, let target = sample.trial.target {
                                var cross = Path()
                                for direction in [-1.0, 1.0] {
                                    cross.move(to: CGPoint(x: p.x - 3.5, y: p.y - 3.5 * direction))
                                    cross.addLine(to: CGPoint(x: p.x + 3.5, y: p.y + 3.5 * direction))
                                }
                                context.stroke(
                                    cross, with: .color(coral),
                                    style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                guard !compact, labelCount < 4 else { continue }
                                let label = context.resolve(
                                    Text(target).font(.system(size: 12, weight: .medium)).foregroundColor(coral)
                                )
                                let width = label.measure(in: size).width + 8
                                for offset in [-20.0, 20.0, -40.0, 40.0] {
                                    let box = CGRect(
                                        x: max(plot.minX, min(p.x - width / 2, plot.maxX - width)),
                                        y: p.y + offset - 9, width: width, height: 18)
                                    guard box.minY >= 0, box.maxY <= plot.maxY,
                                        !occupied.contains(where: { $0.intersects(box) }),
                                        !points.contains(where: { box.insetBy(dx: -3, dy: -4).contains($0) })
                                    else { continue }
                                    context.fill(Path(roundedRect: box, cornerRadius: 4), with: .color(canvas))
                                    context.draw(label, at: CGPoint(x: box.midX, y: box.midY))
                                    occupied.append(box)
                                    labelCount += 1
                                    break
                                }
                            }
                        }
                    }.contentShape(Rectangle()).onTapGesture { location in
                        // The word labels are above or below the line. Use the same
                        // horizontal intervals as the hover detail and the markers.
                        if let i = nearest(to: location.x, in: points) {
                            inspect(samples[i].trial)
                        }
                    }
                }.contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point):
                            let id = nearest(to: point.x, in: points).map { samples[$0].id }
                            if id != hover { hover = id }
                        case .ended: hover = nil
                        }
                    }
                    // Only VoiceOver needs one control per sample. Overlapping
                    // invisible buttons intercepted clicks on adjacent points.
                    .accessibilityChildren {
                        ForEach(samples) { sample in
                            Button(detail(sample)) { inspect(sample.trial) }
                        }
                    }
            }.frame(height: 168)
        }
    }
    private func nearest(to x: CGFloat, in points: [CGPoint]) -> Int? {
        guard !points.isEmpty else { return nil }
        var low = 0, high = points.count - 1
        while low < high {
            let mid = (low + high) / 2
            if points[mid].x < x { low = mid + 1 } else { high = mid }
        }
        if low > 0 && x - points[low - 1].x <= points[low].x - x { return low - 1 }
        return low
    }
    func legend(_ name: String, raw: Bool) -> some View {
        HStack(spacing: 6) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1)); path.addLine(to: CGPoint(x: 19, y: 1))
            }
            .stroke(raw ? muted : ink, style: StrokeStyle(lineWidth: 2, dash: raw ? [4, 3] : [])).frame(
                width: 19, height: 2)
            Text(name)
        }.fixedSize()
    }
    func detail(_ sample: SpeedSample) -> String {
        let t = sample.trial
        let word = t.finalHit == false ? "\(t.target ?? "") → \(t.chosen)" : t.chosen
        return "\(word)   ·   \(SpeedSample.time(sample.seconds))   ·   \(Int(sample.wpm.rounded())) WPM"
            + (showRaw ? "   ·   \(Int(sample.raw.rounded())) raw" : "")
    }
}
