import Cocoa

enum Palette {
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

final class SuggestionSurface: NSView {
    static let singleRowHeight: CGFloat = 40
    private(set) var buttons = [NSButton]()
    private(set) var disclosure: NSButton?
    private(set) var addButton: NSButton?
    private(set) var cancelButton: NSButton?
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

final class WordButton: NSButton {
    var targetWord = false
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
        if targetWord && !chosen {
            Palette.secondary.setStroke()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7).stroke()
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
        let contentWidth: CGFloat
        if let image {
            contentWidth = max(0, min(19, textRect.width))
            let height = round(contentWidth * image.size.height / image.size.width)
            let frame = NSRect(
                x: round(textRect.midX - contentWidth / 2), y: round(bounds.midY - height / 2),
                width: contentWidth, height: height)
            image.draw(
                in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        } else {
            contentWidth = min(text.size().width, textRect.width)
            text.draw(in: textRect)
        }
        if hint > 0 {
            let x = round(textRect.midX + contentWidth / 2) + 9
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

// One renderer for the system input panel and the practice text view.
// Each host owns its own placement, focus, and commit behavior.
extension SuggestionSurface {
    private func action(
        _ title: String, x: CGFloat, width: CGFloat, primary: Bool,
        tag: Int, owner: AnyObject, selector: Selector, help: String
    ) -> NSButton {
        let b = WordButton(frame: NSRect(x: x, y: bounds.height - 35, width: width, height: 30))
        b.isBordered = false
        b.focusRingType = .none
        b.chosen = primary
        b.tag = tag
        b.target = owner
        b.action = selector
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        b.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: title == "+" ? 17 : 12, weight: .medium),
                .foregroundColor: primary ? Palette.selectedText : Palette.secondary, .paragraphStyle: style,
            ])
        b.setAccessibilityLabel(help)
        b.toolTip = help
        addSubview(b)
        return b
    }

    private static func editor(
        _ entry: WordEntry, width: CGFloat,
        owner: AnyObject, choose: Selector
    ) -> SuggestionSurface {
        let w = min(420, width)
        let row = SuggestionSurface(
            frame: NSRect(x: 0, y: 0, width: w, height: entry.example.isEmpty ? 40 : 74))
        if !entry.example.isEmpty {
            let title = (entry.includeExample ? "✓  " : "○  ") + "Remember after “" + entry.example + "”   ⇥"
            let button = row.action(
                title, x: 5, width: w - 10, primary: false, tag: WordEntry.context, owner: owner,
                selector: choose, help: "Tab to toggle saving the phrase in Dictionary")
            button.frame.origin.y = 4
        }
        let prompt = entry.spelling.isEmpty ? "Type with both hands" : entry.spelling + "│"
        let field = NSTextField(labelWithString: entry.error.isEmpty ? prompt : entry.error)
        field.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        field.textColor = entry.spelling.isEmpty ? Palette.secondary : Palette.ink
        field.lineBreakMode = .byTruncatingHead
        field.frame = NSRect(x: 12, y: row.bounds.height - 29, width: max(1, w - 146), height: 18)
        row.addSubview(field)
        row.cancelButton = row.action(
            "Esc", x: w - 129, width: 40, primary: false,
            tag: WordEntry.cancel, owner: owner, selector: choose, help: "Cancel and keep the original draft")
        row.addButton = row.action(
            "Save ⌘", x: w - 86, width: 81, primary: !entry.word.isEmpty,
            tag: WordEntry.add, owner: owner, selector: choose, help: "Save to Dictionary and insert this word")
        return row
    }

    static func choices(
        _ model: Suggestions, availableWidth: CGFloat, reviewing: Bool = false,
        targetWord: Int? = nil, owner: AnyObject, choose: Selector, toggle: Selector? = nil,
        page: Selector? = nil, maximumChoiceWidth: CGFloat = 162
    ) -> SuggestionSurface {
        if let entry = model.entry, entry.phase == .editing {
            return editor(entry, width: availableWidth, owner: owner, choose: choose)
        }
        let cycling = model.entry?.phase == .cycling
        let focused = cycling || model.entry?.phase == .focused
        let addWidth: CGFloat = model.entry == nil ? 0 : focused ? 98 : 31
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let selectedFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let originalFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        let detailFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        let hasNext = !model.next.isEmpty && (!model.allowsDisclosure || model.expanded)
        let toggleWidth: CGFloat = addWidth + (model.allowsDisclosure ? 26 : 0)
        let divided = hasNext && !model.words.isEmpty
        let more = !model.limited && model.words.count > 4
        let gap: CGFloat = 3, inset: CGFloat = 5
        let limit = min(568, availableWidth)
        let pages: CGFloat = more ? (page == nil ? 22 : 36) : 0
        let nextPrefix: CGFloat = 45
        // Keep Graphite's click targets stable with the smaller labels.
        let wordMeasure = NSFont.systemFont(ofSize: 14, weight: .semibold)
        let keysIcon = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "As typed")
        func widths(_ words: [String], budget: CGFloat, primary: Bool = false) -> [CGFloat] {
            let natural = words.enumerated().map { offset, word -> CGFloat in
                let literal = primary && model.page.lowerBound + offset == model.original
                if literal && keysIcon != nil { return 40 }
                return max(
                    40,
                    min(
                        maximumChoiceWidth,
                        ceil((word as NSString).size(withAttributes: [.font: wordMeasure]).width) + 20))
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
        let size = NSSize(width: max(topWidth, nextWidth), height: divided ? 76 : singleRowHeight)
        let row = SuggestionSurface(frame: NSRect(origin: .zero, size: size))
        row.divided = divided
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
            b.target = owner
            b.action = choose
            b.chosen = !focused && index == model.selected && index >= 0
            b.showsSpace = b.chosen && !reviewing
            b.targetWord = index == targetWord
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
            if original {
                b.image = keysIcon?.withSymbolConfiguration(.init(paletteColors: [color]))
            }
            let name =
                index < 0
                ? "Insert " + word : word + (original ? ", original keys" : "") + (b.chosen ? ", selected" : "")
            let help =
                index < 0
                ? "Click to insert this word."
                : reviewing
                    ? "Press Space again to change the previous word."
                    : "Tap ⌘ on your typing side to cycle choices. Space accepts. Esc keeps the original keys."
            b.setAccessibilityLabel(name + (b.targetWord ? ", exercise target" : ""))
            b.setAccessibilityHelp(help)
            b.toolTip = (original ? "As typed · " + model.words[index] : word) + "\n" + help
            row.addSubview(b)
            row.buttons.append(b)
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
            let title = "\(model.selected/4+1)/\((model.words.count+3)/4)"
            let frame = NSRect(x: size.width - pages - inset - toggleWidth, y: y, width: pages, height: 30)
            if let page {
                let control = WordButton(frame: frame)
                control.isBordered = false
                control.focusRingType = .none
                control.target = owner
                control.action = page
                control.tag = model.page.upperBound % model.words.count
                let centered = NSMutableParagraphStyle()
                centered.alignment = .center
                control.attributedTitle = NSAttributedString(
                    string: title,
                    attributes: [
                        .font: detailFont, .foregroundColor: Palette.secondary, .paragraphStyle: centered,
                    ])
                control.toolTip = "Next page of choices"
                control.setAccessibilityLabel("Next page of choices, " + title)
                row.addSubview(control)
            } else {
                label(title, frame: frame)
            }
        }
        if model.entry != nil {
            row.addButton = row.action(
                cycling ? "Add word" : focused ? "Add word ⌘" : "+",
                x: size.width - inset - addWidth + 2, width: addWidth - 2, primary: focused,
                tag: WordEntry.add, owner: owner, selector: choose,
                help: "Cycle to Add word with Command, then press Space. Or click to add a word.")
            (row.addButton as? WordButton)?.showsSpace = cycling
        }
        if model.allowsDisclosure {
            let control = WordButton(
                frame: NSRect(x: size.width - inset - toggleWidth + 2, y: y, width: 24, height: 30))
            control.isBordered = false
            control.focusRingType = .none
            control.chevron = model.expanded
            control.target = owner
            control.action = toggle
            control.toolTip = model.expanded ? "Hide next words" : "Show next words"
            control.setAccessibilityLabel(control.toolTip)
            control.setAccessibilityExpanded(model.expanded)
            row.addSubview(control)
            row.disclosure = control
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
        return row
    }
}
