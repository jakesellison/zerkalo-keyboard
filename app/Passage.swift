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
    let choices: Suggestions?
    let targetIndex: Int?
    let wordStart: Int
    let guided: Bool
    let running: Bool
    let done: Bool
    let focus: Int
    let expanded: Bool
    var text: String { segments.map(\.text).joined() }
    init(_ m: LabModel) {
        guided = !m.exercise.isEmpty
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
        let display = m.entry.active ? Composer.Presentation.full : draft.presentation
        var visible =
            running && m.pad == nil && (!draft.hasTerminator || draft.revealed || m.entry.active) && display != .hidden
            ? draft.liveChoices : nil
        visible?.limited = display == .compact && (m.alternativeTarget ?? 2) < 4
        if visible != nil && draft.canAddWord { visible?.entry = m.entry }
        choices = visible
        targetIndex = m.alternativeTarget.map { $0 - 2 }
        if !shown.isEmpty {
            if let target {
                // A mirrored key can be correct before the decoder has picked
                // the intended word. Grade the chosen word only after commit.
                let matchingText = zip(target.lowercased(), shown.lowercased()).prefix(while: { $0 == $1 })
                    .count
                let correct = m.onTrack ? shown.count : max(m.matchedKeys, matchingText)
                if correct > 0 { segments.append(Segment(text: String(shown.prefix(correct)), tone: .typed)) }
                if correct < shown.count {
                    segments.append(Segment(text: String(shown.dropFirst(correct)), tone: .miss))
                }
            } else {
                segments.append(Segment(text: shown, tone: .typed))
            }
        }
        caret = segments.reduce(0) { $0 + $1.text.utf16.count }
        wordStart = caret - (m.showingPrefix ? shown : draft.shown).utf16.count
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
                    Segment(text: "Type here…", tone: .upcoming))
            }
        }
    }
}

// A height-only change to the clip view need not resize its document.
// Follow the caret after each step of the expand/collapse animation.
private final class PassageScroll: NSScrollView {
    override func layout() {
        super.layout()
        (documentView as? PassageText)?.updateViewport()
    }
}

struct PassageView: NSViewRepresentable {
    let passage: Passage
    let pick: (Int) -> Void
    let activate: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = PassageScroll()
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
        // followCaret sizes the document including the choice row. Automatic
        // resizing would shrink it back to the last glyph during expansion.
        view.isVerticallyResizable = false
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
        view.pick = pick
        view.render(passage, dark: scheme == .dark, reduceMotion: reduceMotion)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 400, height: 100))
    }
}

final class PassageText: NSTextView {
    var pick: ((Int) -> Void)?
    private(set) var choiceRow: SuggestionSurface?
    private var lastViewport = CGSize.zero
    private let choiceGap: CGFloat = 6

    @objc private func choose(_ sender: NSButton) {
        guard sender.superview === choiceRow, let snapshot else { return }
        if sender === choiceRow?.addButton || sender === choiceRow?.cancelButton
            || sender.tag == WordEntry.context
        {
            pick?(sender.tag)
        } else if snapshot.choices?.words.indices.contains(sender.tag) == true {
            pick?(sender.tag + 2)
        }
    }
    private func updateChoices() {
        choiceRow?.removeFromSuperview()
        choiceRow = nil
        guard let snapshot, let choices = snapshot.choices, bounds.width > 120 else { return }
        let row = SuggestionSurface.choices(
            choices, availableWidth: bounds.width - 32,
            targetWord: snapshot.targetIndex, owner: self, choose: #selector(choose(_:)),
            page: #selector(choose(_:)))
        row.wantsLayer = true
        row.layer?.shadowColor = NSColor.black.cgColor
        row.layer?.shadowOpacity = 0.12
        row.layer?.shadowRadius = 3
        row.layer?.shadowOffset = CGSize(width: 0, height: -1)
        addSubview(row)
        choiceRow = row
    }
    let caret = CALayer()
    var activate: (() -> Void)?
    private var snapshot: Passage?
    private var darkMode = false
    private var reduceMotion = false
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
        updateViewport()
    }
    func updateViewport() {
        guard let clip = enclosingScrollView?.contentView else { return }
        let viewport = CGSize(width: bounds.width, height: clip.bounds.height)
        if lastViewport != viewport {
            let resized = lastViewport.width != viewport.width
            lastViewport = viewport
            if resized { updateChoices() }
            followCaret()
        }
    }
    func render(_ passage: Passage, dark: Bool, reduceMotion: Bool) {
        guard passage != snapshot || darkMode != dark || self.reduceMotion != reduceMotion else { return }
        let reclick = passage.focus != snapshot?.focus
        let refresh = passage.choices != snapshot?.choices || passage.targetIndex != snapshot?.targetIndex
        snapshot = passage
        if refresh { updateChoices() }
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
    // On a long first line the panel docks below the visible text. Clip
    // a later line as a whole instead of covering just a few of its words.
    private var textBottom: CGFloat? {
        didSet { if oldValue != textBottom { needsDisplay = true } }
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let textBottom else { super.draw(dirtyRect); return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: bounds.width, height: textBottom)).addClip()
        super.draw(dirtyRect)
        NSGraphicsContext.restoreGraphicsState()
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
        // Reserve the same scroll margin whether the picker is open or closed.
        var clipTextAt: CGFloat?
        var active = caret.frame
        if s.running { active.size.height += choiceGap + SuggestionSurface.singleRowHeight }
        if let row = choiceRow {
            // Align with the active word, just like the input method's marked
            // range. A long word may already have wrapped to a new line.
            let first = layout.glyphIndexForCharacter(at: s.wordStart)
            let start = layout.lineFragmentRect(forGlyphAt: first, effectiveRange: nil)
            let left =
                textContainerOrigin.x + (start.minY == line.minY ? layout.location(forGlyphAt: first).x : 0)
            let fitted = max(8, min(left - 6, bounds.width - row.frame.width - 16))
            var top = caret.frame.maxY + choiceGap
            if s.guided {
                var lineRange = NSRange()
                _ = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &lineRange)
                let next = NSMaxRange(lineRange)
                if next < layout.numberOfGlyphs {
                    // Prefer a completed line. On the first line use the
                    // space after the last whole row that fits instead.
                    if caret.frame.minY >= row.frame.height {
                        top = max(0, caret.frame.minY - row.frame.height - choiceGap)
                    } else {
                        let limit = clip.bounds.height - row.frame.height - choiceGap
                        var i = next
                        while i < layout.numberOfGlyphs {
                            var range = NSRange()
                            let box = layout.lineFragmentUsedRect(forGlyphAt: i, effectiveRange: &range)
                            let bottom = textContainerOrigin.y + box.maxY
                            guard bottom <= limit, NSMaxRange(range) > i else {
                                clipTextAt = textContainerOrigin.y + box.minY
                                break
                            }
                            top = ceil(bottom) + 2
                            i = NSMaxRange(range)
                        }
                    }
                }
            }
            row.setFrameOrigin(NSPoint(x: round(fitted), y: top))
            active = active.union(row.frame)
        }
        textBottom = clipTextAt
        let height = max(clip.bounds.height, ceil(layout.usedRect(for: container).maxY) + 20, active.maxY + 8)
        if height != frame.height { setFrameSize(NSSize(width: frame.width, height: height)) }
        if active.minY < clip.bounds.minY || active.maxY > clip.bounds.maxY {
            scrollToVisible(active.insetBy(dx: 0, dy: -6))
        }
    }
}
