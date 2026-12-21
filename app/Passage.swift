import AppKit
import SwiftUI

// The practice transcript is independent of the decoder's short context window.
// Only accepted text and a live draft belong to the current exercise.
struct Passage: Equatable {
    struct Segment: Equatable {
        enum Tone { case typed, miss, current, upcoming, ghost }
        let text: String
        let tone: Tone
    }
    var segments = [Segment]()
    var caret = 0
    let running: Bool
    let done: Bool
    let focus: Int
    let expanded: Bool
    var text: String { segments.map(\.text).joined() }
    init(_ m: LabModel) {
        running = m.running
        done = m.done
        expanded = m.expanded
        focus = m.focusRequest
        for attempt in m.currentTrials {
            segments.append(
                Segment(text: attempt.chosen + " ", tone: attempt.finalHit == false ? .miss : .typed))
        }
        let draft = m.composer
        let target = m.target
        let shown = m.visibleDraft
        if !shown.isEmpty {
            if let target {
                let correct = zip(target.lowercased(), shown.lowercased()).prefix(while: { $0 == $1 }).count
                if correct > 0 { segments.append(Segment(text: String(shown.prefix(correct)), tone: .typed)) }
                if correct < shown.count {
                    segments.append(Segment(text: String(shown.dropFirst(correct)), tone: .miss))
                }
            } else {
                segments.append(Segment(text: shown, tone: .typed))
            }
        }
        caret = segments.reduce(0) { $0 + $1.text.utf16.count }
        if let target {
            if shown.count < target.count {
                segments.append(Segment(text: String(target.dropFirst(shown.count)), tone: .current))
            }
            for word in m.words.dropFirst(m.position + 1) {
                segments.append(Segment(text: " " + word, tone: .upcoming))
            }
        } else if !done {
            if let ending = draft.inlineEnding {
                segments.append(Segment(text: ending, tone: .ghost))
            } else if draft.raw.isEmpty && running && m.settings.useThumb && !m.prediction.isEmpty {
                segments.append(Segment(text: m.prediction, tone: .ghost))
            } else if segments.isEmpty {
                segments.append(
                    Segment(text: running ? "Type here…" : "Click to start typing…", tone: .upcoming))
            }
        }
    }
}

struct PassageView: NSViewRepresentable {
    let passage: Passage
    let activate: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer(
            containerSize: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        let view = PassageText(frame: scroll.bounds, textContainer: container)
        view.isEditable = false
        view.isSelectable = false
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 12, height: 10)
        view.autoresizingMask = [.width]
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        container.widthTracksTextView = true
        view.wantsLayer = true
        view.layer?.addSublayer(view.caret)
        scroll.documentView = view
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? PassageText else { return }
        view.activate = activate
        view.render(passage, dark: scheme == .dark, reduceMotion: reduceMotion)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 400, height: 100))
    }
}

final class PassageText: NSTextView {
    let caret = CALayer()
    var activate: (() -> Void)?
    private var snapshot: Passage?
    private var darkMode = false
    private var reduceMotion = false
    private var lastWidth: CGFloat = 0
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        activate?()
        followCaret()
    }
    override func resetCursorRects() {
        addCursorRect(visibleRect, cursor: .iBeam)
    }
    override func layout() {
        super.layout()
        guard let clip = enclosingScrollView?.contentView else { return }
        if frame.height < clip.bounds.height {
            setFrameSize(NSSize(width: frame.width, height: clip.bounds.height))
        }
        if lastWidth != bounds.width {
            lastWidth = bounds.width
            followCaret()
        }
    }
    func render(_ passage: Passage, dark: Bool, reduceMotion: Bool) {
        guard passage != snapshot || darkMode != dark || self.reduceMotion != reduceMotion else { return }
        let reclick = passage.focus != snapshot?.focus
        snapshot = passage
        self.reduceMotion = reduceMotion
        darkMode = dark
        let content = NSMutableAttributedString()
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 7
        let font = NSFont.monospacedSystemFont(ofSize: passage.expanded ? 27 : 23, weight: .regular)
        let primary = NSColor(ink)
        let secondary = NSColor(muted)
        for part in passage.segments {
            var attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
            switch part.tone {
            case .typed: attrs[.foregroundColor] = primary
            case .miss:
                attrs[.foregroundColor] = NSColor(coral)
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
            case .current: attrs[.foregroundColor] = passage.running ? secondary : primary
            case .upcoming: attrs[.foregroundColor] = secondary
            case .ghost: attrs[.foregroundColor] = secondary
            }
            content.append(NSAttributedString(string: part.text, attributes: attrs))
        }
        // A zero-width marker lets TextKit locate a caret at the end of a line.
        content.append(
            NSAttributedString(string: "\u{200B}", attributes: [.font: font, .paragraphStyle: style]))
        textStorage?.setAttributedString(content)
        caret.backgroundColor = (dark ? NSColor.white : NSColor.black).cgColor
        caret.isHidden = !passage.running
        caret.removeAnimation(forKey: "blink")
        if passage.running && !reduceMotion {
            let blink = CAKeyframeAnimation(keyPath: "opacity")
            blink.values = [1, 1, 0, 0, 1]
            blink.keyTimes = [0, 0.46, 0.51, 0.94, 1]
            blink.duration = 1.12
            blink.repeatCount = .infinity
            caret.add(blink, forKey: "blink")
        }
        if reclick && passage.running { window?.makeFirstResponder(self) }
        followCaret()
        needsLayout = true
    }
    private func followCaret() {
        guard let s = snapshot, let layout = layoutManager, let container = textContainer,
            bounds.width > 1, let clip = enclosingScrollView?.contentView
        else { return }
        layout.ensureLayout(for: container)
        let glyph = layout.glyphIndexForCharacter(at: s.caret)
        let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let x = textContainerOrigin.x + line.minX + layout.location(forGlyphAt: glyph).x
        let y = textContainerOrigin.y + line.minY
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        caret.frame = CGRect(x: round(x) - 1, y: round(y), width: 2, height: s.expanded ? 32 : 28)
        CATransaction.commit()
        let height = max(clip.bounds.height, ceil(layout.usedRect(for: container).maxY) + 20)
        if height != frame.height { setFrameSize(NSSize(width: frame.width, height: height)) }
        if y < clip.bounds.minY || y + line.height > clip.bounds.maxY {
            scrollToVisible(line.offsetBy(dx: 0, dy: textContainerOrigin.y).insetBy(dx: 0, dy: -5))
        }
    }
}
