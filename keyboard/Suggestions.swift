import Cocoa
import InputMethodKit

private final class SuggestionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// Each client owns its own non-activating panel. The host editor keeps key focus.
final class SuggestionBar: NSObject {
    let inline = InlineEnding()
    private var maximumChoiceWidth: CGFloat = 162
    private var pending: DispatchWorkItem?
    private var onPick: ((Int) -> Void)?
    private var onToggle: (() -> Void)?
    private(set) var addButton: NSButton?
    private var cancelButton: NSButton?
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
        addButton = nil; cancelButton = nil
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
        guard button === addButton || button === cancelButton || buttons.contains(where: { $0 === button })
        else { return }
        onPick?(button.tag)
    }
    private func render(_ model: Suggestions, anchor: NSRect, reviewing: Bool) {
        let positioned = Self.valid(anchor)
        let point = positioned ? NSPoint(x: anchor.minX, y: anchor.midY) : NSEvent.mouseLocation
        guard let bounds = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame
        else { return }
        let panel = window ?? makePanel()
        window = panel
        let row = SuggestionSurface.choices(
            model, availableWidth: bounds.width - 18, reviewing: reviewing,
            owner: self, choose: #selector(choose(_:)), toggle: #selector(toggle(_:)),
            maximumChoiceWidth: maximumChoiceWidth)
        let size = row.frame.size
        buttons = row.buttons
        disclosure = row.disclosure
        addButton = row.addButton; cancelButton = row.cancelButton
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
