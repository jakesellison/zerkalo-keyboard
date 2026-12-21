import Cocoa
import InputMethodKit

private final class SuggestionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private enum Palette {
    static func pair(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(value >> 16) / 255,
                green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
        }
    }
    static let surface = pair(0xfefefe, 0x27282a)
    static let stroke = pair(0xd1d2d4, 0x444548)
    static let hover = pair(0xeaecef, 0x36373a)
    static let ink = pair(0x222326, 0xf3f3f3)
    static let secondary = pair(0x68696e, 0xaaacb2)
    static let selection = pair(0x242527, 0xf3f2ed)
    static let selectedText = pair(0xffffff, 0x212224)
    static let rule = pair(0xdedfe3, 0x353639)
}

private final class SuggestionSurface: NSView {
    var divided = false
    var separators = [CGFloat]()
    override func draw(_ rect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 11, yRadius: 11)
        Palette.surface.setFill()
        shape.fill()
        Palette.stroke.setStroke()
        shape.lineWidth = 1
        shape.stroke()
        Palette.stroke.setFill()
        for x in separators {
            NSRect(x: x, y: bounds.height - 27, width: 1, height: 15).fill()
        }
        if divided {
            Palette.rule.setFill()
            NSRect(x: 11, y: 35, width: bounds.width - 22, height: 1).fill()
        }
    }
}

private final class WordButton: NSButton {
    var chosen = false
    var showsSpace = false
    var chevron: Bool?
    private var hovered = false { didSet { needsDisplay = true } }
    private var tracking: NSTrackingArea?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func draw(_ rect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7)
        if chosen { Palette.selection.setFill(); shape.fill() }
        if !chosen && (hovered || isHighlighted) {
            Palette.hover.setFill()
            shape.fill()
        }
        if let expanded = chevron {
            let path = NSBezierPath()
            let dy: CGFloat = (expanded != isFlipped) ? 1.75 : -1.75
            let x = bounds.midX, y = bounds.midY
            path.move(to: NSPoint(x: x - 3.5, y: y - dy))
            path.line(to: NSPoint(x: x, y: y + dy))
            path.line(to: NSPoint(x: x + 3.5, y: y - dy))
            path.lineWidth = 1.5
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            Palette.secondary.setStroke()
            path.stroke()
            return
        }
        let text = attributedTitle
        let height = ceil(text.size().height)
        let hint: CGFloat = showsSpace && bounds.width >= 51 ? 21 : 0
        let textRect = NSRect(
            x: 6, y: round((bounds.height - height) / 2), width: bounds.width - 12 - hint, height: height)
        text.draw(in: textRect)
        if hint > 0 {
            let x = round(textRect.midX + min(text.size().width, textRect.width) / 2) + 9
            let y = bounds.midY + (isFlipped ? 3 : -3)
            let edge = y + (isFlipped ? -4 : 4)
            let space = NSBezierPath()
            space.move(to: NSPoint(x: x, y: edge))
            space.line(to: NSPoint(x: x, y: y))
            space.line(to: NSPoint(x: x + 11, y: y))
            space.line(to: NSPoint(x: x + 11, y: edge))
            space.lineWidth = 1.25
            space.lineJoinStyle = .round
            space.lineCapStyle = .round
            Palette.selectedText.setStroke()
            space.stroke()
        }
    }
}

// Each client owns its own non-activating panel. The host editor keeps key focus.
final class SuggestionBar: NSObject {
    let inline = InlineEnding()
    private var pending: DispatchWorkItem?
    private var onPick: ((Int) -> Void)?
    private var onToggle: (() -> Void)?
    private(set) var disclosure: NSButton?
    private var generation = 0
    private var window: NSPanel?
    var visible: Bool { window?.isVisible ?? false }
    private(set) var buttons = [NSButton]()
    // A prediction can be the thumb target only when it is the first
    // visible button. Current-word choices always precede the Next row.
    var nextOnlyWord: String? {
        guard visible, let first = buttons.first, first.tag == -1 else { return nil }
        return first.title
    }

    private func makePanel() -> NSPanel {
        let panel = SuggestionPanel(
            contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.title = "Zerkalo suggestions"
        return panel
    }
    func hide(keepingInline: Bool = false) {
        if !keepingInline { inline.hide() }
        generation += 1
        pending?.cancel()
        pending = nil
        onPick = nil
        onToggle = nil
        disclosure = nil
        buttons.removeAll()
        if visible { window?.orderOut(nil) }
        if window?.contentView != nil { window?.contentView = nil }
    }
    deinit { hide() }

    static func anchor(for client: IMKTextInput) -> NSRect {
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        if !valid(rect) {
            let selection = client.selectedRange()
            if selection.location != NSNotFound {
                rect = client.firstRect(
                    forCharacterRange: NSRange(location: selection.location, length: 0), actualRange: nil)
            }
        }
        return rect
    }
    private static func valid(_ r: NSRect) -> Bool {
        r.origin.x.isFinite && r.origin.y.isFinite && r.height > 0 && r.height < 240 && !(r.origin == .zero)
            && NSScreen.screens.contains { $0.frame.contains(NSPoint(x: r.minX, y: r.midY)) }
    }
    static func frame(size: NSSize, anchor: NSRect, screen: NSRect) -> NSRect {
        let bounds = screen.insetBy(dx: 8, dy: 8)
        let below = anchor.minY - 6 - size.height
        let y = below >= bounds.minY ? below : anchor.maxY + 6
        let x = min(max(bounds.minX, anchor.minX - 6), bounds.maxX - size.width)
        return NSRect(
            x: round(x), y: round(min(max(y, bounds.minY), bounds.maxY - size.height)), width: size.width,
            height: size.height)
    }
    func showPad(_ pad: SymbolPad, anchor: NSRect, pick: @escaping (Int) -> Void) {
        hide()
        let positioned = Self.valid(anchor)
        let point = positioned ? NSPoint(x: anchor.minX, y: anchor.midY) : NSEvent.mouseLocation
        guard let bounds = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame
        else { return }
        let panel = window ?? makePanel()
        window = panel
        onPick = pick
        let size = NSSize(width: 272, height: 144)
        let row = SuggestionSurface(frame: NSRect(origin: .zero, size: size))
        func add(_ tag: Int, _ title: String, _ hint: String, at frame: NSRect) {
            let b = WordButton(frame: frame)
            b.isBordered = false
            b.focusRingType = .none
            b.setButtonType(.momentaryChange)
            b.tag = tag
            b.target = self
            b.action = #selector(choose(_:))
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            let key = tag >= 0
            let string = NSMutableAttributedString(
                string: title,
                attributes: [
                    .font: NSFont.systemFont(ofSize: key ? 16 : 12, weight: .medium),
                    .foregroundColor: key ? Palette.ink : Palette.secondary, .paragraphStyle: style,
                ])
            if key {
                string.append(
                    NSAttributedString(
                        string: "  " + hint,
                        attributes: [
                            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
                            .foregroundColor: Palette.secondary, .paragraphStyle: style,
                        ]))
            }
            b.attributedTitle = string
            b.setAccessibilityLabel(key ? "Insert " + title + " using " + hint : title)
            row.addSubview(b)
            buttons.append(b)
        }
        let keys = pad.keys
        for (i, mark) in pad.symbols.enumerated() {
            add(
                i, String(mark), keys[i].uppercased(),
                at: NSRect(x: 6 + (i % 5) * 52, y: 106 - (i / 5) * 34, width: 51, height: 32))
        }
        row.divided = true
        add(-1, "⇧  " + pad.nextTitle, "", at: NSRect(x: 6, y: 4, width: 105, height: 27))
        add(-2, "⌥  Done", "", at: NSRect(x: 181, y: 4, width: 84, height: 27))
        let fallback = NSRect(
            x: bounds.midX - size.width / 2 + 6, y: bounds.minY + size.height + 42, width: 1, height: 1)
        panel.setFrame(
            Self.frame(size: size, anchor: positioned ? anchor : fallback, screen: bounds), display: false)
        panel.contentView = row
        panel.invalidateShadow()
        panel.orderFrontRegardless()
    }
    func show(
        _ model: Suggestions, anchor: NSRect, immediate: Bool, reviewing: Bool = false,
        toggle: (() -> Void)? = nil, pick: @escaping (Int) -> Void
    ) {
        generation += 1
        let current = generation
        pending?.cancel()
        onPick = pick
        onToggle = toggle
        if visible || immediate {
            render(model, anchor: anchor, reviewing: reviewing)
            return
        }
        // Do not flash a new panel for every passing two-letter prefix.
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.generation == current else { return }
            self.pending = nil
            if IsSecureEventInputEnabled() { self.hide(); return }
            self.render(model, anchor: anchor, reviewing: reviewing)
        }
        pending = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.085, execute: task)
    }
    @objc private func toggle(_ button: NSButton) {
        guard button === disclosure, !IsSecureEventInputEnabled() else { return }
        onToggle?()
    }
    @objc private func choose(_ button: NSButton) {
        guard buttons.contains(where: { $0 === button }) else { return }
        onPick?(button.tag)
    }
    private func render(_ model: Suggestions, anchor: NSRect, reviewing: Bool) {
        let positioned = Self.valid(anchor)
        let point = positioned ? NSPoint(x: anchor.minX, y: anchor.midY) : NSEvent.mouseLocation
        guard let bounds = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame
        else { return }
        let panel = window ?? makePanel()
        window = panel
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let selectedFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let originalFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        let detailFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        let hasNext = !model.next.isEmpty && (!model.allowsDisclosure || model.expanded)
        let toggleWidth: CGFloat = model.allowsDisclosure ? 26 : 0
        let divided = hasNext && !model.words.isEmpty
        let more = !model.limited && model.words.count > 4
        let gap: CGFloat = 3, inset: CGFloat = 5
        let limit = min(568, bounds.width - 18)
        let pages: CGFloat = more ? 22 : 0
        let nextPrefix: CGFloat = 45
        // Keep Graphite's click targets stable with the smaller labels.
        let wordMeasure = NSFont.systemFont(ofSize: 14, weight: .semibold)
        let originalMeasure = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)
        func widths(_ words: [String], budget: CGFloat, primary: Bool = false) -> [CGFloat] {
            let natural = words.enumerated().map { offset, word -> CGFloat in
                let literal = primary && model.page.lowerBound + offset == model.original
                let face = literal ? originalMeasure : wordMeasure
                return max(
                    40, min(162, ceil((word as NSString).size(withAttributes: [.font: face]).width) + 20))
            }
            let available = budget - gap * CGFloat(max(0, words.count - 1))
            let factor = min(1, available / max(1, natural.reduce(0, +)))
            return natural.map { floor($0 * factor) }
        }
        func total(_ widths: [CGFloat]) -> CGFloat {
            widths.reduce(0, +) + gap * CGFloat(max(0, widths.count - 1))
        }
        let pageWords = model.page.map { $0 == model.original ? "As typed" : model.words[$0] }
        let splitBefore = Set(
            model.page.dropFirst().filter { $0 == model.original || $0 - 1 == model.original })
        let splitWidth = CGFloat(splitBefore.count) * 6
        // Reserve the Space glyph once, so the panel keeps its width when cycling.
        let hint: CGFloat = reviewing || pageWords.isEmpty ? 0 : 21
        let top = widths(
            pageWords, budget: limit - 2 * inset - pages - toggleWidth - splitWidth - hint, primary: true)
        let next = widths(model.next, budget: limit - nextPrefix - 8)
        let topWidth = total(top) + pages + 2 * inset + toggleWidth + splitWidth + hint
        let nextWidth: CGFloat = hasNext ? total(next) + nextPrefix + 8 : 0
        let size = NSSize(width: max(topWidth, nextWidth), height: divided ? 76 : 40)
        let row = SuggestionSurface(frame: NSRect(origin: .zero, size: size))
        row.divided = divided
        buttons.removeAll()
        func label(_ text: String, frame: NSRect) {
            let field = NSTextField(labelWithString: text)
            field.font = detailFont
            field.alignment = .center
            field.textColor = Palette.secondary
            field.sizeToFit()
            field.frame = NSRect(
                x: frame.minX, y: round(frame.midY - field.frame.height / 2), width: frame.width,
                height: field.frame.height)
            row.addSubview(field)
        }
        func add(_ word: String, index: Int, x: CGFloat, y: CGFloat, width: CGFloat) {
            let b = WordButton(frame: NSRect(x: x, y: y, width: width, height: index < 0 ? 28 : 30))
            b.isBordered = false
            b.focusRingType = .none
            b.setButtonType(.momentaryChange)
            b.tag = index
            b.target = self
            b.action = #selector(choose(_:))
            b.chosen = index == model.selected && index >= 0
            b.showsSpace = b.chosen && !reviewing
            let original = index == model.original
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byTruncatingMiddle
            let color =
                b.chosen ? Palette.selectedText : original || index < -1 ? Palette.secondary : Palette.ink
            b.attributedTitle = NSAttributedString(
                string: word,
                attributes: [
                    .font: index < 0
                        ? NSFont.systemFont(ofSize: 12, weight: .medium)
                        : original ? originalFont : b.chosen ? selectedFont : font,
                    .foregroundColor: color, .paragraphStyle: style,
                ])
            let name =
                index < 0
                ? "Insert " + word : word + (original ? ", original keys" : "") + (b.chosen ? ", selected" : "")
            let help =
                index < 0
                ? "Click to insert this word."
                : reviewing
                    ? "Press Space again to change the previous word."
                    : "Tap ⌘ on your typing side to cycle choices. Space accepts. Esc keeps the original keys."
            b.setAccessibilityLabel(name)
            b.setAccessibilityHelp(help)
            b.toolTip = (original ? model.words[index] : word) + "\n" + help
            row.addSubview(b)
            buttons.append(b)
        }
        let y = size.height - 35
        var x = inset
        let extra = min(12, floor((size.width - topWidth) / CGFloat(max(1, top.count))))
        for (index, width) in zip(model.page, top) {
            if splitBefore.contains(index) {
                row.separators.append(x + 1)
                x += 6
            }
            let buttonWidth = width + extra + (index == model.selected ? hint : 0)
            add(pageWords[index - model.page.lowerBound], index: index, x: x, y: y, width: buttonWidth)
            x += buttonWidth + gap
        }
        if more {
            label(
                "\(model.selected/4+1)/\((model.words.count+3)/4)",
                frame: NSRect(x: size.width - pages - inset - toggleWidth, y: y, width: pages, height: 30))
        }
        disclosure = nil
        if model.allowsDisclosure {
            let control = WordButton(
                frame: NSRect(x: size.width - inset - toggleWidth + 2, y: y, width: 24, height: 30))
            control.isBordered = false
            control.focusRingType = .none
            control.chevron = model.expanded
            control.target = self
            control.action = #selector(toggle(_:))
            control.toolTip = model.expanded ? "Hide next words" : "Show next words"
            control.setAccessibilityLabel(control.toolTip)
            control.setAccessibilityExpanded(model.expanded)
            row.addSubview(control)
            disclosure = control
        }
        if hasNext {
            let base: CGFloat = divided ? 3 : 6
            label("Next", frame: NSRect(x: 7, y: base, width: nextPrefix - 7, height: 28))
            x = nextPrefix
            for (i, width) in next.enumerated() {
                add(model.next[i], index: -i - 1, x: x, y: base, width: width)
                x += width + gap
            }
        }
        let fallback = NSRect(
            x: bounds.midX - size.width / 2 + 6, y: bounds.minY + size.height + 42, width: 1, height: 1)
        let frame = Self.frame(size: size, anchor: positioned ? anchor : fallback, screen: bounds)
        panel.setFrame(frame, display: false)
        row.frame = NSRect(origin: .zero, size: size)
        panel.contentView = row
        panel.invalidateShadow()
        panel.orderFrontRegardless()
    }
}

// A separate, non-activating surface keeps the prediction out of the host's
// document, undo stack, selection and clipboard, even in plain-text editors.
final class InlineEnding {
    private var panel: SuggestionPanel?
    private var pending: DispatchWorkItem?
    private var generation = 0
    var visible: Bool { panel?.isVisible ?? false }
    var isPending: Bool { pending != nil }
    var text: String? { (panel?.contentView as? NSTextField)?.stringValue }
    deinit { hide() }

    func hide() {
        generation += 1
        pending?.cancel()
        pending = nil
        if visible { panel?.orderOut(nil) }
        panel?.contentView = nil
    }

    func preview(
        _ ending: String?, stem: String, anchor: NSRect, client: IMKTextInput, unavailable: @escaping () -> Void
    ) {
        hide()
        guard let ending else { return }
        let id = generation
        // Wait for layout and skip short-lived intermediate prefixes.
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.generation == id, !IsSecureEventInputEnabled() else { return }
            self.pending = nil
            self.draw(ending, stem: stem, anchor: anchor, client: client)
            if !self.visible && self.generation == id { unavailable() }
        }
        pending = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055, execute: task)
    }

    // Chromium can report length 0 despite a nonempty selection offset.
    // In that case probe just the following character to avoid painting over text.
    static func atEnd(_ offset: Int, client: IMKTextInput) -> Bool {
        let length = client.length()
        if length == offset { return true }
        guard offset > 0, offset < NSNotFound, length == 0 || length == NSNotFound else { return false }
        var actual = NSRange(location: NSNotFound, length: 0)
        let following = client.string(from: NSRange(location: offset, length: 1), actualRange: &actual)
        return following?.isEmpty ?? true
    }

    func nextWord(
        _ word: String, after last: RecentWord, client: IMKTextInput, unavailable: @escaping () -> Void
    ) {
        if visible && text == word { return }
        hide()
        let id = generation
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.generation == id, !IsSecureEventInputEnabled() else { return }
            self.pending = nil
            guard last.matches(client) else { return }
            defer { if !self.visible { unavailable() } }
            guard Self.atEnd(NSMaxRange(last.range), client: client) else { return }
            let caret = NSRange(location: NSMaxRange(last.range), length: 0)
            let anchor = SuggestionBar.anchor(for: client)
            self.place(word, caret: caret, anchor: anchor, client: client)
        }
        pending = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.035, execute: task)
    }

    private func draw(_ ending: String, stem: String, anchor: NSRect, client: IMKTextInput) {
        let mark = client.markedRange(), selection = client.selectedRange()
        guard mark.location != NSNotFound, mark.length == stem.utf16.count else { return }
        // Some hosts report the complete active composition as the selection.
        let caret = NSRange(location: NSMaxRange(mark), length: 0)
        guard selection == caret || selection == mark, Self.atEnd(caret.location, client: client) else {
            return
        }
        place(ending, caret: caret, anchor: anchor, client: client, mark: mark, stem: stem)
    }

    private func place(
        _ ending: String, caret: NSRange, anchor: NSRect, client: IMKTextInput, mark: NSRange? = nil,
        stem: String = ""
    ) {
        var actual = NSRange(location: NSNotFound, length: 0)
        var rect = client.firstRect(forCharacterRange: caret, actualRange: &actual)
        var line = NSRect.zero
        let attributes = client.attributes(
            forCharacterIndex: mark.map { $0.length - 1 } ?? 0, lineHeightRectangle: &line)
        if let mark, rect.width > 4 && actual == mark {
            rect = NSRect(x: rect.maxX, y: rect.minY, width: 1, height: rect.height)
        }
        // Chromium reports a negative size for unsupported character ranges.
        // CGRect.height standardizes negative sizes, so check the raw size.
        func usable(_ r: NSRect) -> Bool {
            (8...100).contains(r.size.height) && (0...4).contains(r.size.width) && r.origin != .zero
                && NSScreen.screens.contains { $0.frame.contains(r.origin) }
        }
        let supplied = attributes?.values.compactMap { $0 as? NSFont }.first
        func typeface(height: CGFloat) -> NSFont {
            if let supplied, (0.62...1.05).contains(supplied.pointSize / height) { return supplied }
            // Web editors can report a constant 12 pt font at every zoom.
            return .systemFont(ofSize: round(height * 0.84))
        }
        if !usable(rect) {
            guard usable(line) else { return }
            rect = line
            if let letter = stem.last {
                // The last inline character has an anchor even when the
                // insertion point immediately after it has no rectangle.
                guard line.minX > anchor.minX || stem.count == 1 else { return }
                let font = typeface(height: line.height)
                rect.origin.x += (String(letter) as NSString).size(withAttributes: [.font: font]).width
            }
        } else if usable(anchor) && abs(anchor.midY - rect.midY) <= rect.height + 2 {
            // IMK's range origin can be one line high in native text views.
            rect.origin.y = anchor.minY
            rect.size.height = anchor.height
        }
        guard mark == nil || rect.minX > anchor.minX,
            let screen = NSScreen.screens.first(where: { $0.frame.contains(rect.origin) })
        else { return }
        let font = typeface(height: rect.height)
        let label = NSTextField(labelWithString: ending)
        label.font = font
        label.textColor = NSColor(white: 0.55, alpha: 0.94)
        label.alignment = .left
        label.sizeToFit()
        // NSTextField has two points of built-in text padding.
        let frame = NSRect(
            x: round(rect.minX) - 1, y: round(rect.midY - label.frame.height / 2),
            width: ceil(label.frame.width) + 2, height: ceil(label.frame.height))
        guard screen.visibleFrame.contains(frame), !IsSecureEventInputEnabled() else { return }
        let window =
            panel
            ?? SuggestionPanel(
                contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                backing: .buffered, defer: false)
        panel = window
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.level = .popUpMenu
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.setFrame(frame, display: false)
        window.contentView = label
        window.orderFrontRegardless()
    }
}
