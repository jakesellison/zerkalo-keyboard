import Cocoa
import InputMethodKit

func exerciseController() {
    let clientClass = NSClassFromString("TestClient") as! NSTextView.Type
    let view = clientClass.init()
    view.isAutomaticSpellingCorrectionEnabled = false
    view.isAutomaticTextReplacementEnabled = false
    let controller = InputSession()
    func check(_ ok: Bool, _ label: String) {
        if !ok { print("FAILED", label, view.string.debugDescription, view.markedRange()); exit(1) }
    }
    for hand in TypingHand.allCases {
        var probe = Composer(prefix: "inside the ", oneHand: true)
        probe.settings.hand = hand
        probe.append(probe.physicalKeys("cave"))
        check(probe.engine.hasBaseModel && probe.final == "cave", "bundled model for " + hand.rawValue)
    }
    var probe = Composer(prefix: "I ", oneHand: true)
    probe.append("ooulk")
    probe.consider(["would"])
    check(probe.presentation == .compact && probe.final == "would", "Adaptive surfaces world alongside would")
    probe.settings.panels = .manual
    check(probe.presentation == .hidden && probe.final == "would", "visibility leaves Space unchanged")
    @discardableResult
    func send(
        _ chars: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [],
        _ kind: NSEvent.EventType = .keyDown, repeating: Bool = false
    ) -> Bool {
        let event = NSEvent.keyEvent(
            with: kind, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, characters: chars, charactersIgnoringModifiers: chars,
            isARepeat: repeating, keyCode: code)!
        return controller.handle(event, client: view)
    }
    func type(_ s: String) {
        for c in s {
            if !send(String(c), c == " " ? 49 : 4) {
                view.insertText(String(c), replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }
    }
    func clear() {
        controller.commitComposition(view)
        view.string = ""
        view.setSelectedRange(NSRange(location: 0, length: 0))
    }
    func tapShift() {
        send("", 60, .shift, .flagsChanged); send("", 60, [], .flagsChanged)
    }
    // Across both layouts, deleting a letter after reopening an automatic
    // "As typed" fallback should match deleting it in the original draft.
    let sample = try! String(
        contentsOf: Bundle.main.url(forResource: "words", withExtension: "txt")!, encoding: .utf8)
    for hand in TypingHand.allCases {
        var checked = 0
        for word in sample.split(separator: " ").prefix(1000) where word.count >= 4 {
            var draft = Composer(oneHand: true)
            draft.settings.hand = hand
            let keys = draft.physicalKeys(String(word)) + (hand == .right ? "j" : "f")
            draft.append(keys)
            guard draft.final == keys, draft.shown != keys, !draft.engine.vocabularyWord(keys) else { continue }
            var reopened = draft
            reopened.reopenChoices()
            check(
                reopened.shown == draft.shown && reopened.originalKeys == draft.originalKeys
                    && reopened.readings == draft.readings, "reopen a default literal without reinterpreting it"
            )
            draft.back(); draft.restoreChoices()
            reopened.back(); reopened.restoreChoices()
            check(
                reopened.shown == draft.shown && reopened.final == draft.final
                    && reopened.readings == draft.readings,
                "same Backspace result before and after Space")
            checked += 1
        }
        check(checked > 50, "exercise enough distinct fallback drafts")
        print("Verified \(checked) reopened drafts on \(hand.rawValue)")
    }
    let initialSettings = controller.state.settings
    controller.state.settings.caps = .strong
    controller.state.settings.punctuation = .strong
    controller.state.settings.typos = .strong
    let strong = controller.state.settings
    check(
        try! JSONDecoder().decode(Prediction.self, from: Data("\"Phrases + AI\"".utf8)) == .phrases,
        "migrate legacy next words")
    check(
        !Engine.shared.decode("koilny", "", false, true, "", false, false)[1].contains("'"),
        "disable apostrophe rule")
    for web in [false, true] {
        view.identifier = web ? NSUserInterfaceItemIdentifier("WebEditor") : nil
        controller.state.normal = true
        type("im ")
        check(view.string == "I'm " && controller.state.normal, "pronoun before hand detection")
        clear()
        type(Composer.keys(for: "are") + " " + Composer.keys(for: "you") + ". ")
        check(view.string == "Are you? ", "automatic question at a verified sentence boundary")
        clear()
        type("im ypyinh")
        optionTap()
        type("/ ")
        check(view.string == "I'm typing? ", "question from symbol pad")
        clear()
        for (mark, code, shift) in [("?", UInt16(44), UInt16(60)), ("!", 18, 56)] {
            type("im ypyinh")
            send("", shift, .shift, .flagsChanged)
            check(!send(mark, code, .shift), "literal punctuation passes through")
            view.insertText(mark, replacementRange: NSRange(location: NSNotFound, length: 0))
            send("", shift, [], .flagsChanged)
            type(" ")
            check(view.string == "I'm typing" + mark + " ", "keep typed punctuation")
            type("ok;y ")
            check(view.string.hasSuffix("Okay "), "capital after question or exclamation")
            clear()
        }
        type("im ypyinh ")
        check(view.string == "I'm typing ", "clear swap repaired in the Space event")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        check(
            view.string == "I'm typing " && controller.recent.last?.input.final == "typing",
            "word-only repair before punctuation")
        tapShift()
        check(view.string == "I'm ypyinh ", "word repair undo")
        clear()
        type("im ypyinh hi")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        check(
            view.hasMarkedText() && view.string.hasPrefix("I'm typing "),
            "fast typing keeps the repair without interrupting the next draft")
        clear()
        type("yhoulh ")
        check(view.string == "Though ", "repair a missed shared key on Space")
        tapShift()
        check(view.string == "yhoulh ", "restore original keys after pair correction")
        clear()
        type("yhoulh")
        send("", 53)
        type(" ")
        check(view.string == "yhoulh ", "respect explicit raw pair")
        clear()
        view.string = "Text to keep"
        view.setSelectedRange(NSRange(location: 0, length: 0))
        type("im ypyinh.")
        check(view.hasMarkedText(), "pausing at a period keeps the current draft active")
        type(" ")
        check(
            view.string == "I'm typing. Text to keep" && view.selectedRange().location == 12,
            "preserve suffix and caret")
        tapShift()
        check(view.string == "I'm ypyinh. Text to keep", "undo preserves following text")
        clear()
        type("im ypyinh yo lii im ypyinh ")
        check(view.string == "I'm typing to see I'm typing ", "repeated swaps need no pause")
        clear()
        type("im ypyinh")
        send("", 53)
        type(" ")
        check(view.string == "I'm ypyinh ", "explicit raw spelling wins")
        clear()
        view.string = "Now/ "
        view.setSelectedRange(NSRange(location: 5, length: 0))
        type("im ypyinh. ")
        check(view.string == "Now/ I'm typing. ", "word commit after a gap")
        tapShift()
        check(view.string == "Now/ I'm ypyinh. ", "partial undo cannot replace earlier text")
        clear()
        type("pli;li li;ii iy nihink. ")
        check(view.string == "Please li;ii it behind. ", "one insertion during the Space callback")
        type("hillo ")
        let committed = view.string
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.55))
        check(
            view.string == committed && committed == "Please li;ii it behind. Hello ",
            "a later word cannot rewrite an earlier sentence")
        for spelling in ["im", "i'm", "i’m"] {
            clear()
            type(spelling + " ypyinh. ")
            let expected = spelling.contains("’") ? "I’m" : "I'm"
            check(view.string == expected + " typing. ", "word commit after typed and automatic apostrophes")
            tapShift()
            check(view.string == expected + " ypyinh. ", "undo preserves contraction")
        }
        clear()
        controller.state.settings.hand = .left
        type(Composer.keys(for: "are", hand: .left) + " " + Composer.keys(for: "you", hand: .left) + ". ")
        check(view.string == "Are you? ", "left hand separate period")
        clear()
        controller.state.settings = strong
    }
    view.identifier = nil
    controller.state.settings = initialSettings
    print("Word commit, stable prior text, punctuation and undo passed")
    if CommandLine.arguments.contains("--bench-delete") {
        var times = [Double]()
        for _ in 0..<12 {
            clear()
            type("piuji,yly ")
            for _ in 0..<10 {
                let t = ProcessInfo.processInfo.systemUptime
                check(send("", 51), "benchmark delete")
                times.append(1000 * (ProcessInfo.processInfo.systemUptime - t))
            }
            check(view.string.isEmpty, "all deleted")
        }
        times.sort()
        print("120 deletes, median and 95th percentile ms", times[60], times[114])
        return
    }
    func optionTap(_ code: UInt16 = 61) {
        send("", code, .option, .flagsChanged); send("", code, [], .flagsChanged)
    }
    type("hillo"); optionTap()
    check(
        controller.pad != nil && controller.bar.visible && view.hasMarkedText(),
        "opening numbers keeps the draft")
    if let row = controller.bar.buttons.first?.superview,
        let image = row.bitmapImageRepForCachingDisplay(in: row.bounds)
    {
        row.cacheDisplay(in: row.bounds, to: image)
        try! image.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "build/number-pad.png"))
    }
    type("n ")
    check(view.string == "hello! " && controller.pad == nil, "literal exclamation after a word")
    optionTap(); type("yu.ipo; ")
    check(view.string == "hello! 12.3540 " && controller.pad == nil, "multi-digit decimal then normal space")
    type("hillo ")
    check(view.string == "hello! 12.3540 hello ", "return to letters")
    clear()
    type("koiln"); optionTap(); type("my ")
    check(view.string == "doesn't ", "mirrored contraction ending")
    clear()
    type("koiln'y ")
    check(view.string == "doesn't ", "physical apostrophe in mirrored word")
    clear()
    type("koiln' ")
    check(!controller.state.afterApostrophe, "space ends the contraction")
    clear()
    type("ooulk"); controller.state.cycle()
    optionTap(); type(",")
    check(view.string == "world," && !view.hasMarkedText(), "punctuation preserves a manual choice")
    clear()
    optionTap(); type("u"); tapShift(); type("lio")
    check(view.string == "2:34" && controller.pad?.page == 0, "time separator restores digits")
    optionTap()
    check(controller.pad == nil && view.string == "2:34", "leave without adding a space")
    clear()
    type("hillo"); optionTap()
    check(send("", 53) && controller.pad == nil && view.hasMarkedText(), "escape cancels numbers only")
    type(" ")
    check(view.string == "hello ", "escape retained word")
    clear()
    send("", 61, .option, .flagsChanged)
    _ = send("x", 7, .option)
    send("", 61, [], .flagsChanged)
    check(controller.pad == nil, "ordinary Option shortcut")
    controller.state.settings.symbolShortcut = false
    optionTap()
    check(controller.pad == nil, "shortcut disabled")
    controller.state.settings.symbolShortcut = true
    controller.state.settings.hand = .left
    optionTap(58); type("qwertasdfg ")
    check(view.string == "1234567890 ", "left hand number layout")
    clear()
    controller.state.settings.hand = .right
    optionTap(); tapShift(); tapShift()
    check(controller.pad?.page == 2 && controller.bar.buttons.count == 17, "more symbols")
    controller.bar.buttons[0].performClick(nil)
    check(view.string == "[" && controller.pad == nil, "click to insert")
    optionTap(); clear()
    check(controller.pad == nil && !controller.bar.visible, "blur closes pad")
    print("Number pad, symbols, cancel, clicks, chords and both hands passed")
    for hand in TypingHand.allCases {
        controller.state.settings.hand = hand
        controller.state.settings.useLearnedCorrections = false
        let keys = Composer.keys(for: "somone", hand: hand)
        type(keys)
        check(
            controller.state.suggestions?.words == [keys, "someone", "somone"]
                && controller.state.presentation == .full && controller.state.shown == keys,
            "visible second choice for an internal gap on " + hand.rawValue)
        type(" ")
        check(view.string == keys + " ", "recovery never changes Space")
        clear()
        type(String(keys.prefix(2)))
        send("", 51); send("", 51)
        type(keys)
        check(controller.state.recovery == "someone", "fully erased starts still allow recovery")
        send("", hand.command, .command, .flagsChanged); send("", hand.command, [], .flagsChanged)
        type(" ")
        check(view.string == "someone ", "thumb picks recovery on " + hand.rawValue)
        clear()
        type(keys); send("", 53)
        check(view.string == keys, "escape preserves the physical keys")
        clear()
    }
    controller.state.settings = Settings()
    type("minuil")
    check(
        controller.state.final == "venues" && controller.state.readings[3] == "minutes",
        "preserve a less frequent exact word")
    send("", 51)
    check(controller.state.recovery == nil, "discard stale recovery on backspace")
    clear()
    type("lomonp")
    check(send("", 51), "remove wrong final key")
    type("i")
    check(controller.bar.visible && controller.state.recovery == "someone", "recovery after retyping")
    type(" ")
    check(view.string == "lomoni ", "recovery still leaves Space alone")
    clear()
    type("p")
    check(send("", 51) && !controller.state.editingInitial, "fully erased draft resets edit state")
    type("piuji")
    check(controller.state.inlineEnding == "ct", "fresh completion after erasing a false start")
    clear()
    var repaired = Composer(raw: "piujiyl", oneHand: true, readings: ["perfect", "perfect", "perfect"])
    repaired.back()
    repaired.restoreChoices()
    check(
        repaired.shown == "perfec" && repaired.final == "perfec" && repaired.originalKeys == "piujiy",
        "a repair keeps the visible stem and the actual keys for Escape")
    check(
        repaired.readings.contains("perfect") && !repaired.readings.contains("piuji,"),
        "choices extend the visible stem without suggesting reconstructed keys")
    var gap = Composer(oneHand: true)
    gap.settings.panels = .manual
    gap.append("lomoni")
    check(gap.presentation == .hidden && gap.recovery == "someone", "honor manual panels")
    gap.consider(["somones", "somonex"], late: true)
    check(
        gap.final == "somone" && gap.recovery == nil && gap.readings.count == 6,
        "late forecasts keep their original four slots")
    for mode in [Correction.careful, .disabled] {
        var protected = Composer()
        protected.settings.correction = mode
        protected.append("lomoni")
        check(protected.recovery == nil, "honor correction preferences")
    }
    print("Dictionary recovery preserves Space, selection, Escape, both hands and late forecasts")
    let learned = PracticeProfile(
        substitutions: ["x,": 0.5], omissions: ["houlk": "should"], missedRepeats: true)
    controller.state.settings.practiceProfiles = ["Right": learned]
    type("ni,y y;,i i,;,y yi,y ")
    check(view.string == "next taxi exact text ", "practice transfers across words")
    clear()
    type("oi houlk")
    check(
        controller.state.final == "gould" && controller.state.readings[3] == "should",
        "missing initial stays opt-in")
    controller.state.cycle()
    type(" ")
    check(view.string == "we should ", "select learned missing initial")
    clear()
    type(";lo")
    check(controller.state.final != "also" && controller.state.readings[3] == "also", "suggest repeated L")
    clear()
    type("ouk")
    check(controller.state.final != "work" && controller.state.readings.contains("work"), "suggest repeated O")
    clear()
    type("houlk")
    check(
        controller.state.final == "gould" && controller.state.readings.contains("should"),
        "keep exact name outside context")
    clear()
    type("no, ")
    check(view.string != "box ", "protect a dangling comma")
    clear()
    type("ni,y")
    check(send("", 53) && view.string == "ni,y", "literal after learned substitution")
    clear()
    controller.state.settings.useLearnedCorrections = false
    check(controller.state.settings.learn && controller.state.settings.activeProfile == nil, "learning only")
    type("ni,y ")
    check(view.string == "ni,y ", "assistance off")
    clear()
    controller.state.settings.learn = false
    controller.state.settings.useLearnedCorrections = true
    type("ni,y ")
    check(view.string == "next ", "saved assistance without new learning")
    clear()
    controller.state.settings.learn = true
    controller.state.settings.correction = .careful
    type("ni,y ")
    check(view.string == "ni,y ", "careful bypasses practice")
    clear()
    controller.state.settings = Settings()
    let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    let shifted: [String: (String, UInt16)] = [";": (":", 41), ",": ("<", 43), ".": (">", 47), "/": ("?", 44)]
    func capital(_ letter: Character, _ hand: TypingHand) {
        let key = Composer.keys(for: letter.lowercased(), hand: hand)
        let (text, code) = shifted[key] ?? (key.uppercased(), 4)
        let expected = controller.state.shown + String(letter)
        check(send(text, code, .shift), "handled Shift + " + key)
        if controller.state.final != expected {
            check(controller.state.suggestions?.words.contains(expected) == true, "visible capital " + expected)
            check(send("", 125, .option), "cycle capital " + expected)
        }
        check(view.string == expected, "capital " + expected)
        check(controller.bar.addButton?.title == "+", "every capital offers Add word: " + expected)
    }
    for hand in TypingHand.allCases {
        controller.state.settings.hand = hand
        for letter in alphabet {
            clear()
            capital(letter, hand); type(" ")
            check(view.string == String(letter) + " ", "single capital on " + hand.rawValue)
        }
        clear()
        for letter in alphabet { capital(letter, hand) }
        type(" ")
        check(view.string == alphabet + " ", "entire alphabet in one word")
        clear()
        for letter in "NASA" { capital(letter, hand) }
        check(send("", 51) && view.string == "NAS", "delete one capital")
        capital("A", hand); type(" ")
        check(view.string == "NASA ", "edit and accept acronym")
    }
    clear()
    controller.state.settings = Settings()
    send("Y", 16, .shift)
    send("", 54, .command, .flagsChanged); send("", 54, [], .flagsChanged)
    type(" ")
    check(view.string == "T ", "Command chooses the paired capital")
    clear()
    type("hillo")
    check(!send("?", 44, .shift) && view.string == "hello", "question mark after word remains punctuation")
    clear()
    type("i ")
    check(view.string == "i ", "old settings preserve lowercase i")
    clear()
    controller.state.settings.smartCaps = true
    for web in [false, true] {
        view.identifier = web ? NSUserInterfaceItemIdentifier("WebEditor") : nil
        controller.state.normal = true
        type("ok;y ni,i! ")
        check(view.string == "Okay nice! ", "sentence case when one-hand detection arrives late")
        clear()
        controller.state.normal = true
        controller.state.settings.hand = .left
        type(Composer.keys(for: "okay", hand: .left) + " ")
        check(view.string == "Okay ", "left-hand sentence case after switching")
        clear()
        controller.state.settings.hand = .right
        controller.state.normal = true
        type("ok;y"); tapShift(); type(" ")
        check(view.string == "okay ", "manual case override on returning to one hand")
        clear()
        type("okay nice! ")
        check(view.string == "okay nice! ", "physical two-hand text stays literal")
        clear()
        type("hillo ")
        view.setSelectedRange(NSRange(location: 0, length: view.string.utf16.count))
        type("ok;y ")
        check(view.string == "Okay ", "sentence case when replacing a whole message")
        clear()
        type("hillo ")
        // A chat editor can empty the field without changing input clients.
        view.string = ""
        view.setSelectedRange(NSRange(location: 0, length: 0))
        type("ok;y ")
        check(view.string == "Okay " && controller.state.prefix == "Okay ", "fresh message drops stale context")
        // Sending a message can clear the editor without a Return key or
        // a commit callback. Exercise both pass-through and marked drafts.
        for prior in ["both hands", "100", "abc@abc", "ok;y"] {
            clear()
            type(prior)
            check(controller.state.literal || view.hasMarkedText(), "exercise a live draft")
            view.string = ""
            view.setSelectedRange(NSRange(location: 0, length: 0))
            type("ok;y")
            check(view.hasMarkedText() && view.string == "Okay", "restart after host cleared " + prior)
            type(" ")
            check(view.string == "Okay " && controller.state.prefix == "Okay " && controller.recent.count == 1,
                "Space keeps only the fresh draft")
        }
        for key in [UInt16(49), UInt16(51)] {
            clear()
            type("hillo")
            view.string = ""
            view.setSelectedRange(NSRange(location: 0, length: 0))
            check(!send(key == 49 ? " " : "", key) && view.string.isEmpty && controller.state.raw.isEmpty,
                "Space and Backspace pass through without resurrecting a removed draft")
        }
        for literal in ["both hands", "123", "abc@"] {
            clear()
            type(literal + "ok;y ")
            check(view.string == literal + "ok;y ", "keep a continuing literal word intact")
        }
        clear()
        type("abc@")
        view.setSelectedRange(NSRange(location: 0, length: view.string.utf16.count))
        type("ko ")
        check(view.string == "Do ", "typing over a selected literal starts a new word")
        clear()
        type("ok;y")
        send("", 53)
        type("o ")
        check(view.string == "ok;yo ", "Escape stays literal within the same word")
        clear()
        type("ok;y")
        send("", 53)
        view.string = ""
        view.setSelectedRange(NSRange(location: 0, length: 0))
        type("oi ")
        check(view.string == "We ", "Escape cannot lock the next message")
        clear()
        type("abc@")
        view.string = ""
        view.setSelectedRange(NSRange(location: 0, length: 0))
        let beforeLeft = controller.state.settings
        controller.state.settings.hand = .left
        controller.state.settings.caps = .off
        type(Composer.keys(for: "okay", hand: .left) + " ")
        check(view.string == "okay ", "left-handed recovery with Caps off")
        controller.state.settings = beforeLeft
        clear()
        send("", 51)
        type("ok;y ")
        check(view.string == "Okay ", "empty field after a host deletion")
        clear()
        for (prior, expected) in [("Finished. ", "Okay "), ("Still typing ", "okay ")] {
            view.string = prior
            view.setSelectedRange(NSRange(location: prior.utf16.count, length: 0))
            controller.state.normal = true
            type("ok;y ")
            check(view.string == prior + expected, "switch back at a verified boundary " + prior)
            clear()
        }
        controller.state.normal = true
        type("ok;y"); send("", 53)
        check(view.string == "ok;y", "Escape after switching hands")
        clear()
        controller.state.settings.smartCaps = false
        controller.state.normal = true
        type("ok;y ")
        check(view.string == "okay ", "disabled Smart Caps during mode switch")
        clear()
        controller.state.settings.smartCaps = true
    }
    view.identifier = nil
    type("i ")
    check(view.string == "I ", "capitalize the pronoun")
    tapShift()
    check(view.string == "i ", "undo capitalization")
    clear()
    type("i"); send("", 53); type(" ")
    check(view.string == "i ", "literal lowercase i")
    clear()
    type("i, i. il ")
    check(view.string == "I, I. Is ", "pronoun with punctuation and longer words")
    clear()
    type("i'm ")
    check(view.string == "I'm ", "capitalize pronoun before apostrophe")
    clear()
    type("ai ")
    check(view.string == "ai ", "two hands remain literal")
    clear()
    type("i")
    send("", 125, .option)
    type(" ")
    check(view.string == "i ", "manual lowercase wins")
    clear()
    controller.state.settings.hand = .left
    type("e ")
    check(view.string == "I ", "left side pronoun")
    clear()
    controller.state.settings.hand = .right
    type("hillo. hillo! hillo? hillo, hillo ")
    check(view.string == "Hello. Hello! Hello? Hello, hello ", "sentence marks and commas")
    clear()
    controller.state.engine.applyVocabulary("eBay")
    type(Composer.keys(for: "ebay") + " ")
    check(view.string == "eBay ", "personal casing overrides sentence start")
    controller.state.engine.applyVocabulary("")
    clear()
    controller.state.settings.hand = .left
    type(Composer.keys(for: "hello", hand: .left) + " ")
    check(view.string == "Hello ", "left-hand sentence start")
    controller.state.settings.hand = .right
    clear()
    type("im youui yhiyui oimi ")
    check(view.string == "I'm you're they're we've ", "positive contractions")
    clear()
    type("hillo"); tapShift(); type(" ")
    check(view.string == "hello ", "manual lowercase at sentence start")
    clear()
    for (prior, result) in [
        ("Hi. ", "Hello"), ("Dr. ", "hello"), ("Hi! “", "Hello"), ("hey\n", "Hello"), ("hey ", "hello"),
        ("1.2 ", "hello"), ("\u{200B}", "Hello"), ("\u{FEFF}", "Hello"), ("$ ", "hello"),
    ] {
        view.string = prior
        view.setSelectedRange(NSRange(location: prior.utf16.count, length: 0))
        type("hillo ")
        check(view.string == prior + result + " ", "sentence boundary " + prior)
        clear()
    }
    type("do you want that too")
    controller.commitComposition(view)
    check(send("?", 44, .shift) && view.string == "do you want that too?", "mark after a committed word")
    check(controller.state.suggestions?.words == ["?", "Z"], "keep mirrored Z available")
    send("", 125, .option)
    check(view.string == "do you want that tooZ", "literal Z after word")
    clear()
    type("hillo")
    check(!send("?", 44, .shift) && view.string == "Hello", "live question mark still goes to editor")
    clear()
    type("hillo "); send("?", 44, .shift); type("oom ")
    check(view.string == "Hello Zoom ", "word starting with Z after a space")
    clear()
    capital("Z", .right)
    clear()
    controller.state.settings = Settings()
    for (mark, code) in shifted.values {
        send(mark, code, .shift)
        check(send("", 53) && view.string == mark, "literal symbol " + mark)
        clear()
    }
    type("."); tapShift(); type(" ")
    check(view.string == "X ", "tap Shift on a lone mirrored mark")
    clear()
    send("Y", 16, .shift)
    controller.bar.buttons.first(where: { $0.title == "T" })?.performClick(nil)
    check(view.string == "T" && view.hasMarkedText(), "click keeps the capital editable")
    capital("V", .right); type(" ")
    check(view.string == "TV ", "click then continue spelling")
    clear()
    print("All 26 capitals, exact spelling, deletion and acronym tests passed on both hands")
    check(send("<", 43, .shift) && view.string == "C", "Shift comma is capital C")
    type(";n ")
    check(view.string == "Can ", "continue a word after capital C")
    clear()
    send("<", 43, .shift); type(" ")
    check(view.string == "C ", "single capital C")
    tapShift()
    check(view.string == "< ", "undo keeps actual shifted symbol")
    clear()
    send("<", 43, .shift)
    check(send("", 53) && view.string == "<", "Escape keeps less than")
    clear()
    type("hillo")
    check(!send("<", 43, .shift) && view.string == "hello", "literal less than after a word")
    clear()
    controller.state.normal = true
    check(!send("<", 43, .shift), "ordinary two-handed less than")
    clear()
    for (keys, expected) in [
        ("koilny", "doesn't"), ("koiln'y", "doesn't"), ("koiln’y", "doesn’t"), ("koilny.", "doesn't."),
        ("koilny!", "doesn't!"),
    ] {
        type(keys + " hillo ")
        check(view.string == expected + " hello ", "contraction and next word " + keys)
        clear()
    }
    type("koilny ")
    check(send("", 51) && view.string == "doesn't", "reopen contraction")
    check(send("", 51) && view.string == "doesn'", "remove final letter only")
    type("y ")
    check(view.string == "doesn't ", "retype after inserted apostrophe")
    clear()
    check(send(":", 41, .shift) && view.string == "A", "shifted semicolon is capital A")
    type("nk ")
    check(view.string == "And ", "capitalize A word")
    clear()
    send(":", 41, .shift)
    check(send("", 53) && view.string == ":", "escape preserves colon")
    clear()
    send(":", 41, .shift)
    type(" ")
    check(view.string == "A ", "standalone capital A")
    tapShift()
    check(view.string == ": ", "undo restores literal colon")
    clear()
    type("hillo")
    check(!send(":", 41, .shift) && view.string == "hello", "colon after a word goes to the host")
    clear()
    controller.state.normal = true
    check(!send(":", 41, .shift), "two-handed colon stays literal")
    clear()
    type("hillo")
    check(view.string == "hello" && view.hasMarkedText(), "live marked text")
    type(" ooulk ")
    check(view.string == "hello world " && !view.hasMarkedText(), "commit")
    type("this is a normal test ")
    check(view.string == "hello world this is a normal test ", "switch to two hands")
    type("hillo ")
    check(view.string.hasSuffix("test hello "), "return to one hand")
    clear()
    type("hillo"); check(send("", 53), "escape handled"); type(" ")
    check(view.string == "hillo ", "escape")
    clear()
    type("hillo"); check(send("", 51), "delete handled"); type("o ")
    check(view.string == "hello ", "delete and retype")
    clear()
    type("ooulk"); send("", 54, .command, .flagsChanged); send("", 54, [], .flagsChanged); type(" ")
    check(view.string == "world ", "right command")
    clear()
    type("ypinh"); check(send("", 125, .option), "option down"); type(" ")
    check(view.string == "typing ", "typo")
    clear()
    type("hillo"); check(!send("c", 8, .command), "shortcut passes through")
    check(view.string == "hello" && !view.hasMarkedText(), "shortcut ends composition")
    clear()
    type("h"); check(send("", 51), "delete only letter")
    check(view.string.isEmpty && !view.hasMarkedText(), "delete all")
    clear()
    view.string = "before foo after"; view.setSelectedRange(NSRange(location: 7, length: 3)); type("hillo")
    controller.commitComposition(view)
    check(view.string == "before hello after", "replace selection")
    clear()
    type("hillo@example.org hillo123 ")
    check(view.string == "hillo@example.org hillo123 ", "literal handles and identifiers")
    clear()
    type("hillo"); check(!send("", 123), "left arrow passes through")
    check(!view.hasMarkedText() && view.string == "hello", "navigation commits")
    clear()
    let bar = controller.bar
    do {
        let original = controller.state.settings
        for web in [false, true] {
            view.identifier = web ? NSUserInterfaceItemIdentifier("WebEditor") : nil
            for hand in TypingHand.allCases {
                clear()
                controller.state.settings.hand = hand
                controller.state.settings.caps = .strong
                controller.state.settings.panels = .adaptive
                controller.state.normal = true
                let keys = Composer.keys(for: "do", hand: hand)
                type(keys)
                check(controller.state.final == "Do", "short question opener after two-handed input")
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
                check(bar.visible && bar.buttons.prefix(2).map { $0.title.lowercased() } == ["do", keys],
                    "short opener and original keys are both reachable")
                type(" ")
                check(view.string == "Do ", "Space accepts the question opener")
                clear()
                controller.state.normal = true
                controller.state.settings.caps = .off
                type(keys + " ")
                check(view.string == "do ", "detection independent of Caps")
            }
            clear()
            controller.state.settings.hand = .right
            controller.state.settings.caps = .strong
            controller.state.normal = true
            type("oi ")
            check(view.string == "We ", "another high-confidence mirrored opener")
            clear()
            type("this was typed ")
            view.string = ""
            view.setSelectedRange(NSRange(location: 0, length: 0))
            type("ko you ")
            check(view.string == "Do you ", "empty chat field after two-handed message")
            clear()
            type("this was typed ")
            type("ko")
            check(view.string.hasSuffix(" ko") && !bar.visible, "protect ordinary typing mid-sentence")
            tapThumb()
            check(bar.visible && controller.state.final == "do", "thumb requests a one-hand reading")
            type(" ")
            check(view.string.hasSuffix(" do "), "accept a requested reading")
            for literal in ["ok", "no", "hi", "you", "look", "only", "koala"] {
                clear()
                controller.state.normal = true
                type(literal + " ")
                check(view.string == literal + " ", "ordinary typing stays literal " + literal)
            }
            clear()
            controller.state.normal = true
            type("ko")
            send("", 53)
            check(view.string == "ko", "Escape keeps the literal opener")
            clear()
            controller.state.normal = true
            type("this is ko")
            send("", 54, .command, .flagsChanged)
            check(!send("c", 8, .command), "Command shortcut passes while protecting normal typing")
            send("", 54, [], .flagsChanged)
            check(!bar.visible && view.string.hasSuffix(" ko"), "shortcut does not decode a word")
        }
        clear()
        view.identifier = nil
        controller.state.settings = original
    }
    do {
        let file = controller.dictionaryURL
        defer { try? FileManager.default.removeItem(at: file) }
        let oldSettings = controller.state.settings
        controller.state.settings.panels = .full
        check(!send("", 48), "Tab stays native without an active suggestion")
        func commandStep(_ code: UInt16) {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.055))
            send("", code, .command, .flagsChanged)
            send("", code, [], .flagsChanged)
        }
        for hand in TypingHand.allCases {
            controller.state.settings.hand = hand
            if hand == .right { type("yhi ") }
            type(Composer.keys(for: hand == .left ? "words" : "acc", hand: hand))
            let count = controller.state.liveChoices?.words.count ?? 0
            check(count > 0 && controller.state.canAddWord, "Add word candidates " + hand.rawValue)
            for _ in 0..<count { commandStep(hand.command) }
            check(
                bar.addButton?.title == "Add word" && (bar.addButton as? WordButton)?.showsSpace == true,
                "Command reaches plus")
            if let row = bar.addButton?.superview,
                let image = row.bitmapImageRepForCachingDisplay(in: row.bounds)
            {
                row.cacheDisplay(in: row.bounds, to: image)
                try! image.representation(using: .png, properties: [:])!.write(
                    to: URL(fileURLWithPath: "build/command-add.png"))
            }
            commandStep(hand.command)
            check(
                controller.state.liveChoices?.selected == 0 && bar.addButton?.title == "+",
                "Command wraps to first")
            for _ in 0..<count { commandStep(hand.command) }
            let unchanged = view.string
            check(
                send(" ", 49) && bar.addButton?.title == "Save ⌘" && view.string == unchanged,
                "Space opens editor without committing")
            check(send("", 53) && view.string == unchanged, "Escape from add keeps draft")
            clear()
        }
        controller.state.settings.hand = oldSettings.hand
        type("miu,il")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
        let draft = view.string
        check(bar.addButton != nil && send("", 48), "Tab focuses Add word")
        check(bar.addButton?.title == "Add word ⌘", "focused action label")
        func tapForWord() {
            send("", 54, .command, .flagsChanged)
            send("", 54, [], .flagsChanged)
        }
        tapForWord()
        check(bar.addButton?.title == "Save ⌘", "tap Command to enter literal editor")
        type("Test")
        check(view.string == draft && send("", 53) && view.string == draft, "Escape retains original draft")
        check(!FileManager.default.fileExists(atPath: file.path), "cancel never saves")
        bar.addButton?.performClick(nil)
        type("Vercx")
        check(send("", 51), "literal editor Backspace")
        type("el")
        if let row = bar.addButton?.superview, let image = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
            row.cacheDisplay(in: row.bounds, to: image)
            try! image.representation(using: .png, properties: [:])!.write(
                to: URL(fileURLWithPath: "build/add-word.png"))
        }
        tapForWord()
        check(view.string == "Vercel" && !view.hasMarkedText(), "Save replaces just the draft")
        check(try! String(contentsOf: file, encoding: .utf8) == "Vercel\n", "exact case")
        let again = try! PersonalWords.add("Vercel", to: file)
        check(again == "Vercel\n", "duplicate does not append")
        check((try? PersonalWords.add("more words", to: file)) == nil, "reject phrases")
        clear(); type("miu,il ")
        check(view.string == "Vercel ", "next use reads the new word")
        clear()
        view.string = "we deploy to "
        view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
        controller.state.prefix = view.string
        type("miu,il")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
        check(send("", 48), "focus add with context")
        tapForWord()
        type("Vercel")
        if let row = bar.addButton?.superview, let image = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
            row.cacheDisplay(in: row.bounds, to: image)
            try! image.representation(using: .png, properties: [:])!.write(
                to: URL(fileURLWithPath: "build/add-phrase.png"))
        }
        tapForWord()
        let phrase = try! String(contentsOf: file, encoding: .utf8)
        check(phrase == "Vercel\nwe deploy to Vercel\n", "example automatically saved alongside word")
        check(
            try! PersonalWords.add("Vercel", context: "we deploy to", to: file) == phrase,
            "example deduplicated")
        let predictions =
            controller.state.engine.decoder?.invokeMethod("continuations", withArguments: ["we deploy to "])?
            .toArray() as? [String]
        check(predictions?.first == "Vercel", "example predicts next word")
        clear()
        controller.state.settings.panels = .adaptive
        for suffix in [".", ",", ";", "/"] {
            type(",oki" + suffix)
            check(controller.state.canAddWord, "mirrored ending available " + suffix)
            clear()
        }
        type(",oki.")
        check(controller.state.hasTerminator, "period provisionally ends code")
        let original = controller.state.final
        commandStep(54)
        check(bar.addButton != nil, "Command shows plus for mirrored X")
        for _ in 0..<6 where bar.addButton?.title != "Add word" { commandStep(54) }
        check(bar.addButton?.title == "Add word" && send(" ", 49), "Space opens Add word for X")
        check(send("", 53), "cancel mirrored word")
        clear()
        type(",oki. ")
        check(view.string == original + " ", "ordinary Space retains punctuation")
        clear()
        type(",oki.")
        commandStep(54)
        bar.addButton?.performClick(nil)
        type("Codex")
        commandStep(54)
        check(view.string == "Codex", "replace entire draft including X")
        clear()
        type(",oki. ")
        check(view.string == "Codex ", "saved spelling takes precedence over punctuation")
        clear()
        type(",oki.. ")
        check(view.string == "Codex. ", "real punctuation after saved spelling")
        clear()
        // Shift-M, Shift-comma shows MC / M<. The mirror picker must
        // still allow a completely different literal spelling.
        func typeMC() {
            check(send("M", 46, .shift) && send("<", 43, .shift), "shifted draft")
            check(view.string == "MC" && bar.buttons.map { $0.title } == ["MC", "M<"]
                && bar.addButton?.title == "+", "acronym offers Add word")
        }
        typeMC()
        if let row = bar.addButton?.superview, let image = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
            row.cacheDisplay(in: row.bounds, to: image)
            try! image.representation(using: .png, properties: [:])!.write(
                to: URL(fileURLWithPath: "build/acronym-plus.png"))
        }
        bar.addButton?.performClick(nil)
        check(send("", 53) && view.string == "MC", "cancel preserves acronym")
        type(" ")
        check(view.string == "MC ", "plus never changes Space")
        clear()
        typeMC()
        commandStep(54)
        check(view.string == "M<", "cycle through both capital options")
        commandStep(54)
        check(bar.addButton?.title == "Add word" && send(" ", 49), "Command selects plus for acronym")
        check(send("V", 9, .shift) && send("M", 46, .shift), "enter literal VM")
        commandStep(54)
        check(view.string == "VM" && !view.hasMarkedText(), "VM replaces MC")
        check((try! String(contentsOf: file, encoding: .utf8)).hasSuffix("VM\n"), "save exact acronym")
        clear()
        type("mm ")
        check(view.string == "VM ", "saved VM resolves on its mirrored keys")
        clear()
        try! String(repeating: "a", count: 20000).write(to: file, atomically: true, encoding: .utf8)
        check((try? PersonalWords.add("New", to: file)) == nil, "dictionary limit")
        check(try! String(contentsOf: file, encoding: .utf8).count == 20000, "failure preserves original")
        type("uuuuuuuu")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
        check(bar.addButton != nil, "unknown names still offer Add word")
        bar.addButton?.performClick(nil)
        type("Unsaved")
        controller.commitComposition(view)
        check(view.string == "uuuuuuuu" && !bar.visible, "loss of focus discards literal spelling")
        clear()
        controller.state.settings = oldSettings
        controller.state.engine.applyVocabulary("")
        print("Add word, literal draft, cancellation, save, casing, deduplication and size limit passed")
    }
    type("puikijy")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(
        view.string == "predict" && bar.buttons.map { $0.title } == ["predict", "As typed"],
        "real correction before literal fallback")
    type(" ")
    check(view.string == "predict ", "Space accepts dictionary repair")
    tapShift()
    check(view.string == "puikijy ", "undo the suggested word")
    clear()
    type("puikijy")
    check(send("", 53) && view.string == "puikijy", "Escape still keeps the original keys")
    clear()
    type("Puikijy. ")
    check(view.string == "Predict. ", "capitalize and keep punctuation")
    clear()
    type("pUikijy milk uuuuuuu ")
    check(view.string == "pUikijy milk uuuuuuu ", "protect mixed case, known words and unknown sequences")
    clear()
    type("hillo")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(!bar.visible && view.string == "hello", "clear match stays quiet")
    tapThumb()
    check(
        bar.visible && view.string == "hello" && bar.buttons.last?.title == "As typed",
        "reveal without changing a clear word")
    tapThumb()
    check(view.string == "hello", "ignore a single press delivered twice")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.06))
    tapThumb()
    check(view.string == "gesso", "cycle after revealing")
    clear()
    type("piopl")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(
        view.string == "peopl" && bar.inline.text == "e" && bar.inline.visible && !bar.visible,
        "confident ending stays inline")
    type(" ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(!bar.visible && view.string == "people ", "Space keeps clear matches quiet")
    tapThumb()
    check(bar.visible && view.string == "people ", "reveal after Space without cycling")
    clear()
    view.string = "later"; view.setSelectedRange(NSRange(location: 0, length: 0))
    type("piopl")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(
        !bar.inline.visible && bar.buttons.first?.title == "people",
        "fallback if a hidden word cannot appear inline")
    clear()
    type("h;mi")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(
        bar.buttons.count == 4 && bar.buttons.first?.title == "have" && bar.buttons.last?.title == "As typed",
        "show original alongside a three-way tie")
    clear()
    type("ooul")
    check(view.string == "woul", "keep the visible prefix on an ambiguous abbreviation")
    type("k")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(bar.buttons.map { $0.title } == ["would", "world"], "medium confidence shows two words")
    clear()
    type("ooulk")
    check(controller.state.suggestions?.words == ["would", "world", "ooulk"], "suggestions")
    send("", 54, .command, .flagsChanged); send("", 54, [], .flagsChanged)
    check(controller.state.suggestions?.selected == 1 && view.string == "world", "highlight follows thumb")
    check(bar.visible, "panel visible")
    if let row = bar.buttons.first?.superview,
        let image = row.bitmapImageRepForCachingDisplay(in: row.bounds)
    {
        row.cacheDisplay(in: row.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(
            to: URL(fileURLWithPath: "build/panel.png"))
    }
    check(bar.buttons.map { $0.attributedTitle.string } == ["would", "world", "As typed"], "panel buttons")
    check(send("", 125, [.numericPad, .function]) && view.string == "ooulk", "down arrow advances")
    check(send("", 125) && view.string == "would", "down arrow wraps")
    check(send("", 125) && view.string == "world", "down arrow selects second")
    type(" ")
    check(view.string == "world " && controller.reviewing, "accept immediately and allow another tap")
    type("h")
    check(!bar.visible && !controller.reviewing, "next word ends review")
    clear()
    check(!send("", 125), "down arrow passes through without a panel")
    type("ypinh")
    check(controller.state.suggestions?.words.contains("typing") == true, "suggest typo correction")
    send("", 125, .option)
    check(bar.buttons.count >= 2, "correction panel")
    bar.buttons[1].performClick(nil)
    check(view.string == "typing" && !view.hasMarkedText() && bar.buttons.isEmpty, "click commits correction")
    type(" ")
    check(view.string == "typing ", "only one space after click")
    check(send("", 51) && view.string == "typing" && view.hasMarkedText(), "reopen clicked correction")
    clear()
    type("ypinh")
    send("", 125, .option)
    bar.buttons[1].performClick(nil)
    check(send("", 51) && view.string == "typin" && view.hasMarkedText(), "edit click before Space")
    type("h ")
    check(view.string == "typing ", "finish a clicked word after retyping")
    clear()
    type("ypinh")
    send("", 125, .option)
    bar.buttons[1].performClick(nil)
    view.string = "hosted"
    view.setSelectedRange(NSRange(location: 6, length: 0))
    check(!send("", 51) && view.string == "hosted", "leave replaced click to host")
    clear()
    type("hil")
    for _ in 1...4 { send("", 125, .option) }
    check(bar.buttons.first?.tag == 4, "next page")
    check(send("", 53) && bar.buttons.isEmpty && view.string == "hil", "cancel suggestion")
    clear()
    type("ooulk  ")
    check(view.string == "world " && controller.reviewing, "double space cycles once")
    type(" ")
    check(view.string == "ooulk ", "triple space cycles again")
    type(" hillo ")
    check(view.string == "would hello ", "cycle wraps and continue")
    check(send("", 51) && view.string == "would hello" && view.hasMarkedText(), "reopen prior word")
    check(send("", 51) && view.string == "would hell", "preserve chosen prefix")
    type("o")
    check(view.string == "would hello", "rebuild prefix")
    check(send("", 51) && view.string == "would hell", "backspace appended letter")
    for _ in 1...4 { _ = send("", 51) }
    check(view.string == "would " && send("", 51) && view.string == "would", "reach earlier word")
    type("  ")
    check(view.string == "world ", "reopened word can cycle")
    clear()
    type("ypinh  ")
    check(view.string == "typing ", "cycle to repair")
    check(send("", 51) && send("", 51) && view.string == "typin", "reopen correction")
    type("h ")
    check(view.string == "typing ", "retype correction")
    clear()
    type("hillo ")
    view.string = "other "
    view.setSelectedRange(NSRange(location: 6, length: 0))
    check(!send("", 51) && view.string == "other ", "do not edit a changed word")
    clear()
    type("hillo ")
    view.setSelectedRange(NSRange(location: 1, length: 0))
    check(!send(" ", 49) && view.string == "hello ", "no stale cycle on cursor movement")
    clear()
    type("ooulk ")
    controller.lastSpace = 0
    check(!send(" ", 49) && view.string == "would ", "slow Space passes through")
    clear()
    type("this is normal  ")
    check(view.string == "this is normal  ", "preserve ordinary spaces")
    clear()
    type("hillo ")
    check(send("", 51), "reopen for literal suffix")
    type("s ")
    check(view.string == "hellos ", "preserve prefix with left hand")
    print("Thumb cycling, edit history, stale ranges, corrected prefixes and normal spacing passed")
    for text in ["https://pu", "foo_pu", "a@pu", "abc123pu", String(repeating: "x", count: 24)] {
        var draft = Composer()
        draft.continueWord(before: text, complete: text.count < 24)
        check(draft.endingStem == nil, "skip non-word boundaries and clipped prefixes")
    }
    clear()
    view.string = "puabc"
    view.setSelectedRange(NSRange(location: 2, length: 3))
    type("l")
    check(controller.state.endingStem == nil, "typing over a selection does not attach a prefix")
    clear()
    view.string = "Pu"
    view.setSelectedRange(NSRange(location: 2, length: 0))
    type("lhinh")
    check(controller.state.suggestions?.words.first == "Pushing", "label the whole word in editor case")
    send("", 53)
    check(view.string == "Pulhinh", "Escape restores only physical suffix keys")
    for web in [false, true] {
        view.identifier = web ? NSUserInterfaceItemIdentifier("WebEditor") : nil
        for hand in TypingHand.allCases {
            clear()
            controller.state.settings.hand = hand
            view.string = "take on pu"
            view.setSelectedRange(NSRange(location: 10, length: 0))
            let keys = Composer.keys(for: "shing", hand: hand)
            type(String(keys.dropLast()))
            check(view.string == "take on pushin" && !bar.buttons.contains { $0.title == "shin" },
                "use the editor prefix for the whole draft")
            type(String(keys.suffix(1)))
            check(view.string == "take on pushing" && view.markedRange() == NSRange(location: 10, length: 5)
                && controller.state.final == "shing", "only mark the new suffix")
            type(" ")
            check(view.string == "take on pushing ", "commit a continued word")
            check(send("", 51) && send("", 51) && view.string == "take on pushin", "reopen the suffix")
            type(String(keys.suffix(1)) + " ")
            check(view.string == "take on pushing ", "keep the prefix through repeated Backspace")
            for _ in 0...keys.count { check(send("", 51), "delete back to the editor prefix") }
            check(view.string == "take on pu", "stop at the unmarked prefix")
            type(keys + " ")
            check(view.string == "take on pushing ", "resume after erasing the entire suffix")
        }
    }
    controller.state.settings.hand = .right
    func editLastLetter() {
        clear()
        view.string = "different model"
        view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
        check(!send("", 51), "let the host delete its own text")
        view.insertText("", replacementRange: NSRange(location: view.string.utf16.count - 1, length: 1))
        type("l")
        check(view.string == "different modes" && view.markedRange().length == 1, "only the suffix is marked")
    }
    view.identifier = NSUserInterfaceItemIdentifier("WebEditor")
    editLastLetter()
    type(" ")
    check(view.string == "different modes ", "Space keeps the visible suffix")
    editLastLetter()
    check(bar.buttons.map { $0.title } == ["modes", "model"], "the panel labels the two complete words")
    check(bar.addButton?.title == "+", "suffix picker offers Add word")
    bar.addButton?.performClick(nil)
    check(controller.entry.fixedPrefix == "mode" && send("", 53) && view.string == "different modes",
        "suffix editor keeps the already committed stem")
    check(send("", 51) && view.string == "different mode", "erase only the host suffix")
    type("l")
    check(bar.buttons.map { $0.title } == ["modes", "model"], "repeat host suffix edit")
    send("", 125, .option)
    type(" ")
    check(view.string == "different model ", "select physical letter instead")
    editLastLetter()
    bar.buttons[0].performClick(nil)
    type(" ")
    check(view.string == "different modes ", "click changes only the suffix")
    editLastLetter()
    send("", 53)
    check(view.string == "different model", "Escape restores original letter")
    clear()
    type("l")
    check(controller.state.endingStem == nil, "editing does not carry to another word")
    var missingRange = Composer()
    missingRange.append("l")
    missingRange.offerEndings(after: "")
    check(missingRange.suggestions?.words == ["s", "l"], "unavailable context offers just letters")
    missingRange.append("i")
    check(missingRange.endingStem == nil, "continuing the word clears the suffix labels")
    view.identifier = nil
    for hand in [TypingHand.right, .left] {
        controller.state.settings.hand = hand
        let keys = Composer.keys(for: "model", hand: hand)
        clear()
        type(keys)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
        check(bar.buttons.prefix(2).map { $0.title } == ["model", "modes"], "adaptive shows both endings")
        type(" ")
        check(view.string == "model ", "first attempt keeps normal ranking")
        check(send("", 51) && send("", 51) && view.string == "mode", "delete the shared final key")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.16))
        type(String(keys.suffix(1)))
        send("", 125, .option)
        type(" ")
        check(view.string == "modes ", "retyping after a pause allows selecting the other ending")
        clear()
        type(keys)
        check(send("", 51), "edit before Space")
        type(String(keys.suffix(1)))
        check(view.string == "model", "quick retry does not guess which ending was intended")
        check(
            bar.visible && bar.buttons.prefix(2).map { $0.title } == ["model", "modes"],
            "quick retry refreshes both endings synchronously")
        type(" ")
        check(view.string == "model ", "previous word remains selectable")
    }
    controller.state.settings.hand = .right
    print("Edited suffixes, exact alternatives and fresh rankings passed")
    clear()
    type("hilloooulk ")
    check(view.string == "hilloooulk ", "no automatic word splitting")
    clear()
    type("a normal test yypinj ")
    check(view.string == "a normal test typing ", "switching hands on a typo")
    clear()
    type("ooulk ")
    controller.lastSpace = ProcessInfo.processInfo.systemUptime - 1.5
    check(send(" ", 49) && view.string == "world ", "slow second tap")
    clear()
    type("ooulk ")
    send("", 54, .command, .flagsChanged); send("", 54, [], .flagsChanged)
    check(view.string == "would " && controller.reviewing, "right command never accepts an unseen word")
    type(" ")
    send("", 54, .command, .flagsChanged); check(!send("c", 8, .command), "copy shortcut passes")
    send("", 54, [], .flagsChanged)
    check(view.string == "world " && !controller.reviewing, "shortcut never cycles")
    clear()
    type("ooulk ")
    check(!send(" ", 49, .shift) && view.string == "would ", "literal second space passes")
    clear()
    type("hillo ")
    for _ in 0..<5 { type("ooulk ") }
    check(controller.recent.count == 6, "keep adjoining words")
    clear()
    print("Word boundaries, slow Space and Command before and after acceptance passed")
    type("piuji")
    check(controller.state.suggestions?.original == 3, "identify original keys without reordering")
    check(
        view.string == "perfe"
            && controller.state.suggestions?.words == ["perfect", "perfectly", "perfection", "piuji"],
        "screenshot completion")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.16))
    check(bar.visible && bar.buttons[0].attributedTitle.string == "perfect", "first choice rendered")
    check(
        bar.inline.visible && bar.inline.text == "ct" && view.string == "perfe"
            && view.selectedRange().location == 5, "gray ending outside text")
    if let row = bar.buttons.first?.superview, let image = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
        row.cacheDisplay(in: row.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(
            to: URL(fileURLWithPath: "build/completion.png"))
    }
    type(" ")
    check(view.string == "perfect " && !bar.inline.visible, "accept completion")
    check(send("", 51) && view.string == "perfect" && bar.visible, "reopen completion with choices")
    check(send("", 51) && view.string == "perfec" && bar.visible, "immediate delete")
    check(send("", 51) && view.string == "perfe" && bar.visible, "immediate delete again")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.17))
    check(
        view.string == "perfe" && bar.visible && controller.state.final == "perfe",
        "show options without restoring suffix")
    type(" ")
    check(view.string == "perfe ", "confirm a deliberate shortening")
    clear()
    for web in [false, true] {
        view.identifier = web ? NSUserInterfaceItemIdentifier("WebEditor") : nil
        for (hand, keys, draft) in [(TypingHand.right, "yypoj", "typoj"), (.left, "ttqwf", "typof")] {
            controller.state.settings.hand = hand
            type(keys)
            let before = controller.state.suggestions?.words
            check(view.string == draft && before?.contains("typo") == true, "readable draft before Space")
            type(" ")
            check(view.string == keys + " ", "keep the existing As typed behavior")
            check(
                send("", 51) && view.string == draft && view.hasMarkedText(),
                "first Backspace restores the readable draft")
            check(
                controller.state.suggestions?.words == before && bar.visible, "restore choices with the draft")
            check(send("", 51) && view.string == "typo", "second Backspace removes only the typo")
            type(" ")
            check(view.string == "typo ", "accept the repaired spelling")
            clear()
            for held in [false, true] {
                type(keys + " ")
                check(send("", 51) && view.string == draft, "restore on first tap")
                check(
                    send("", 51, repeating: held) && view.string == "typo", "two deletes remove the extra key")
                check(
                    send("", 51, repeating: held) && view.string == "typ",
                    "three deletes leave the visible prefix")
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.10))
                check(
                    view.string == "typ" && controller.state.final == "typ",
                    "refresh never puts a deleted letter back")
                type(Composer.keys(for: "o", hand: hand) + " ")
                check(view.string == "typo ", "extend after repeated delete")
                clear()
            }
            type(keys + " ")
            check(send("", 51), "reopen for choosing a suggestion")
            send("", 125, .option)
            type(" ")
            check(view.string == "typo ", "select a suggestion after reopening")
            clear()
        }
        controller.state.settings.hand = .right
        type("yypoj")
        send("", 125, .option)
        send("", 125, .option)
        type(" ")
        check(send("", 51) && view.string == "yypoj", "respect an explicitly selected As typed")
        clear()
        type("yypoj ")
        check(
            send("", 51) && send("", 53) && view.string == "yypoj", "Escape keeps literal keys after reopening")
        clear()
        type("piuji ")
        check(
            send("", 51) && send("", 51, repeating: true) && view.string == "perfec", "back into a completion")
        type("p")
        check(
            view.string == "perfecp" && controller.state.final == "perfecp",
            "an unknown ending cannot unfold the edited word")
        type(" ")
        check(view.string == "perfecp ", "Space keeps the edited spelling")
        check(send("", 51) && send("", 51) && view.string == "perfec", "repair after a second reopen")
        type("y ")
        check(view.string == "perfect ", "resume normal recognition on a valid ending")
        clear()
        type("ooulk  ")
        check(view.string == "world " && send("", 51) && send("", 51), "edit a cycled word")
        type("p")
        check(
            view.string == "worlp" && controller.state.final == "worlp",
            "retain the selected prefix on an ambiguous edit")
        check(send("", 51), "delete replacement")
        type("k ")
        check(view.string == "world ", "pick the exact reading that preserves the edited prefix")
        clear()
        type("hiniu;yiop ")
        check(
            send("", 51) && send("", 51) && view.string == "generatio",
            "delete a typo to recover a readable prefix")
        type("n ")
        check(view.string == "generation ", "edit a raw fallback into a real word")
        clear()
    }
    view.identifier = nil
    type("piuji,y")
    send("", 51)
    check(send("", 51, repeating: true) && view.string == "perfe", "repeat removes one letter")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.10))
    check(
        bar.visible && bar.buttons.first?.title == "perfe" && bar.buttons.contains { $0.title == "perfect" },
        "refresh choices at end of repeat")
    send("", 51, repeating: true)
    type("i,y")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
    check(view.string == "perfect" && bar.buttons.first?.title == "perfect", "no delayed overwrite after retry")
    clear()
    type("piuji")
    send("", 54, .command, .flagsChanged); send("", 54, [], .flagsChanged)
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    check(view.string == "perfe" && bar.inline.text == "ctly", "cycle to second completion")
    type(" ")
    check(view.string == "perfectly ", "accept second completion")
    clear()
    type("piuji")
    check(send("", 53) && view.string == "piuji", "literal escape")
    clear()
    type("piuji,y ")
    check(view.string == "perfect ", "exact word preserved")
    clear()
    type("piuji")
    for n in (0..<5).reversed() { check(send("", 51) && view.string.count == n, "delete one at a time") }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.18))
    check(!bar.visible && view.string.isEmpty, "no stale suggestions")
    check(!bar.inline.visible, "no stale inline ending after rapid deletion")
    clear()
    type("piuji")
    check(!send("", 123) && view.string == "perfe", "moving away never accepts gray text")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.11))
    check(!bar.inline.visible, "navigation cancels pending ending")
    clear()
    type("piuji")
    type("a")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.11))
    check(!bar.inline.visible && view.string == "piujia", "left-side keys discard completion")
    clear()
    view.string = "later"; view.setSelectedRange(NSRange(location: 0, length: 0))
    type("piuji")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.11))
    check(!bar.inline.visible && view.string == "perfelater", "do not cover existing text")
    print("Inline completion, visible choice, literal, delete and pause tests passed")
    for end in [".", ",", ";", "/", "...", "!", "?", ":", ")", "-", "…"] {
        clear()
        type("pun,u;yion" + end + " ")
        check(view.string == "punctuation" + end + " ", "keep typo repair before " + end)
        clear()
        type("ooulk"); tapThumb(); type(end + " ")
        check(view.string == "world" + end + " ", "keep manually chosen word before " + end)
        clear()
        type("piuji" + end + " ")
        check(view.string == "perfect" + end + " ", "accept completion before " + end)
    }
    for mark in [
        "-", "--", "---", "—", "–", "...", "…", "!!", "?!", "!!--", "—-", "--—", ")", ":", "“", "”", "''", "’",
    ] {
        clear()
        type("hillo" + mark + "hillo ")
        check(view.string == "hello" + mark + "hello ", "resume typing after " + mark)
    }
    for mark in ["–", "—", "…", "”"] {
        clear()
        type("piuji")
        check(!send(mark, 27, [.option, .shift]) && view.string == "perfect", "host inserts " + mark)
        view.insertText(mark, replacementRange: NSRange(location: NSNotFound, length: 0))
        type("hillo ")
        check(view.string == "perfect" + mark + "hello ", "resume after Option punctuation")
    }
    clear()
    type("ypinh"); send("", 125, .option)
    bar.buttons[1].performClick(nil)
    type("--hillo ")
    check(view.string == "typing--hello ", "double hyphen after a candidate click")
    clear()
    type("hillo--,;n you ")
    check(
        view.string == "hello--can you " && controller.state.prefix == "can you ",
        "double hyphen closes a word without disabling the next one")
    clear()
    type("piuji--hillo ")
    check(view.string == "perfect--hello ", "completion before a double hyphen")
    clear()
    type("ooulk")
    tapThumb()
    check(
        send("-", 27) && !view.hasMarkedText() && view.string == "world-", "dash commits selection atomically")
    type("-hillo ")
    check(view.string == "world--hello ", "dash retains thumb choice and resumes decoding")
    clear()
    type("hillo --hillo ")
    check(view.string == "hello --hello ", "dash after a verified word preserves one-handed typing")
    clear()
    type("piuji")
    check(send("-", 27) && view.string == "perfect-", "dash accepts entire completion in one insertion")
    clear()
    let beforeDash = controller.state.settings
    controller.state.settings = strong
    type("im ypyinh.")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.55))
    check(view.hasMarkedText(), "pause before dash keeps the word editable")
    type("--")
    check(view.string == "I'm typing.--", "dash finishes only the current word")
    clear()
    controller.state.settings = beforeDash
    type("hillo—hillo ")
    check(view.string == "hello—hello ", "em dash between mirrored words")
    clear()
    type("--hillo ")
    check(view.string == "--hillo ", "standalone option stays literal")
    clear()
    type("pun,u;yion.")
    check(view.string == "punctuation." && !bar.visible, "terminal period keeps correction before Space")
    check(send("", 51) && view.string == "punctuation", "remove just punctuation")
    clear()
    type("pun,u;yion.hillo ")
    check(view.string == "punctuation.hello ", "next word does not erase preceding repair")
    clear()
    type("hillo. ")
    check(
        view.string == "hello. " && controller.state.prefix.isEmpty && controller.forecast.heads.isEmpty,
        "period closes forecast context")
    type(",;n you ")
    check(
        view.string == "hello. can you " && controller.state.prefix == "can you "
            && controller.forecast.heads.first == "take", "predictions resume after punctuation")
    clear()
    type("ypinh"); tapThumb(); type(". ")
    check(view.string == "typing. ", "preserve explicitly selected repair before a period")
    clear()
    type("ypinh ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(!bar.visible, "do not advertise an already committed correction")
    type(" ")
    check(view.string == "typing ", "explicit post-Space correction edits the committed word")
    clear()
    type("piuji,y ji. pun,yu;yion ")
    check(view.string == "perfect fix punctuation ", "punctuation keys can still act as letters")
    clear()
    type("ooulk ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(!bar.visible && controller.reviewing, "no previous alternatives on first Space")
    type(" ")
    check(bar.visible && view.string == "world ", "deliberately cycle the last word")
    print("Punctuation, corrections, mirrored letters and quiet commits passed")
    clear()
    type(",;n you yp")
    send("", 51)
    type(";")
    check(
        controller.forecast.context == "can you "
            && controller.state.suggestions?.words.contains("take") == true,
        "same-word retry retains matching continuations")
    let retryDefault = controller.state.final
    controller.state.consider(["take"], late: true)
    check(controller.state.final == retryDefault, "late forecast keeps edited Space choice")
    send("", 51); send("", 51); send("", 51)
    check(
        view.string == "can you" && controller.forecast.heads.isEmpty,
        "crossing a word clears its continuations")
    clear()
    type(",;n you")
    tapThumb()
    type(" ")
    check(
        view.string == "can you " && controller.forecast.heads.prefix(2) == ["take", "look"], "instant paths")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
    check(!bar.visible && controller.nextPreview.visible, "pre-commit reveal never leaks into next word")
    check(send("", 125, .option), "explicit post-commit review")
    check(
        bar.disclosure != nil && bar.buttons.allSatisfy { $0.tag >= 0 } && controller.nextPreview.visible,
        "review only on explicit request")
    if let row = bar.buttons.first?.superview, let image = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
        row.cacheDisplay(in: row.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(
            to: URL(fileURLWithPath: "build/compact.png"))
    }
    bar.disclosure?.performClick(nil)
    check(bar.buttons.contains { $0.tag == -1 && $0.title == "take" }, "show next words on request")
    tapThumb()
    check(
        view.string == "can you " && controller.displayedNext == nil,
        "review choices never accept a secondary Next row by thumb")
    bar.disclosure?.performClick(nil)
    check(bar.buttons.allSatisfy { $0.tag >= 0 } && view.string == "can you ", "collapse without typing")
    bar.disclosure?.performClick(nil)
    if let row = bar.buttons.first?.superview, let image = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
        row.cacheDisplay(in: row.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(
            to: URL(fileURLWithPath: "build/forecast.png"))
    }
    bar.buttons.first { $0.tag == -1 }?.performClick(nil)
    check(
        view.string == "can you take " && controller.forecast.heads.first == "a",
        "accept one predicted word and advance")
    type("a")
    check(!bar.visible && controller.forecast.heads.isEmpty, "left hand clears predictions")
    type(" normal sentence. you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    check(
        !bar.visible && controller.forecast.heads.isEmpty && view.string.hasSuffix("normal sentence. you "),
        "quiet two handed typing")
    type("hillo ")
    check(
        view.string.hasSuffix("hello ") && controller.forecast.heads.contains("world"),
        "resume predictions on mirrored input")
    clear()
    func tapThumb() {
        send("", 54, .command, .flagsChanged); send("", 54, [], .flagsChanged)
    }
    view.identifier = NSUserInterfaceItemIdentifier("WebEditor")
    type("piuji")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    check(bar.inline.visible && bar.inline.text == "ct", "web editor suffix using last letter geometry")
    for count in (0..<5).reversed() {
        check(send("", 51) && view.string.count == count, "web editor delete through final character")
    }
    check(!view.hasMarkedText() && !bar.inline.visible, "web editor fully cleared")
    clear()
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    check(
        controller.nextPreview.visible && controller.nextPreview.text == "take",
        "web editor next word with unavailable length")
    tapThumb()
    check(view.string == "can you take ", "web editor accepts gray word")
    clear()
    view.string = "later"; view.setSelectedRange(NSRange(location: 0, length: 0))
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    check(
        !controller.nextPreview.visible && view.string == "can you later",
        "web editor does not cover following text")
    check(
        bar.buttons.contains { $0.tag == -1 } && bar.disclosure == nil,
        "keep predictions accessible without inline text")
    tapThumb()
    check(view.string == "can you take later", "right command accepts the visible Next-only fallback")
    clear()
    view.string = "later"; view.setSelectedRange(NSRange(location: 0, length: 0))
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    check(controller.displayedNext == "take", "fallback available before caret moves")
    send("", 54, .command, .flagsChanged)
    view.setSelectedRange(NSRange(location: 0, length: 0))
    send("", 54, [], .flagsChanged)
    check(view.string == "can you later", "fallback cannot insert at stale caret")
    clear()
    view.identifier = nil
    print("Chromium caret fallback, inline acceptance, existing text and final Backspace passed")
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 2.1))
    check(
        !bar.visible && controller.nextPreview.visible && controller.nextPreview.text == "take"
            && view.string == "can you ", "gray word outlasts the review bar")
    for word in ["take", "a", "look", "at", "this", "for", "me"] {
        check(controller.nextPreview.text == word, "expected inline continuation " + word)
        let previous = view.string
        tapThumb()
        check(view.string == previous + word + " ", "accept exactly one word with space")
        tapThumb()
        check(view.string == previous + word + " ", "ignore premature acceptance")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.09))
    }
    tapThumb()
    check(view.string == "can you take a look at this for me ", "extra tap at end does not cycle accepted word")
    check(send("", 51) && view.string == "can you take a look at this for me", "backspace after accepting next")
    clear()
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    view.setSelectedRange(NSRange(location: 0, length: 0))
    tapThumb()
    check(view.string == "can you " && !controller.nextPreview.visible, "never insert at moved caret")
    clear()
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    check(send("", 53) && !controller.nextPreview.visible, "dismiss next")
    tapThumb()
    check(view.string == "can you ", "Escape leaves completed word alone")
    clear()
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.12))
    send("", 54, .command, .flagsChanged); check(!send("c", 8, .command), "copy shortcut passes")
    send("", 54, [], .flagsChanged)
    check(!controller.nextPreview.visible && view.string == "can you ", "shortcut never inserts next word")
    clear()
    type(",;n you y;")
    check(
        controller.state.suggestions?.words.contains("take") == true
            && controller.state.suggestions?.words.contains("look") == false, "narrow next words by keys")
    send("", 54, .command, .flagsChanged); send("", 54, [], .flagsChanged); type(" ")
    check(view.string == "can you take ", "accept a filtered word")
    clear()
    for key in "pin;li.inh" {
        type(String(key))
        if controller.state.raw.count >= 6 {
            check(view.string.hasPrefix("penali"), "retain the decoded prefix across a miss")
        }
    }
    type(" ")
    check(view.string == "penalizing ", "rare word with nearby key")
    clear()
    type("pin;li/inh ")
    check(view.string == "penalizing ", "rare unambiguous word")
    clear()
    for typo in ["jun,yion;liy", "jun,yion;loyy", "jun,yion;ilyy", "jun,yion;liyyy", "jun,yon;liyy"] {
        clear()
        type(typo + " ")
        check(view.string == "functionality ", "one-edit correction on Space " + typo)
        type(" ")
        check(view.string == typo + " ", "recover literal after correction")
    }
    clear()
    type("jun,yion;liy")
    check(send("", 53) && view.string == "jun,yion;liy", "Escape protects literal")
    clear()
    type("jun,Yion;liy hilloooulk ")
    check(view.string == "jun,Yion;liy hilloooulk ", "protect mixed case and unrecognized tokens")
    clear()
    let forecast = Forecast()
    forecast.begin("I think we should ")
    forecast.merge(["puikijy tomorrow"])
    check(!forecast.heads.contains("puikijy"), "reject unknown next words")
    forecast.merge([
        "go for a walk", "go today", "should repeat", "https://example", "have lunch", "try again", "meet",
        "stay", "visit", "ask",
    ])
    check(forecast.heads.count == 6 && !forecast.heads.contains("should"), "distinct predictions")
    forecast.clear()
    check(forecast.heads.isEmpty, "clear all paths")
    let full = String(repeating: "word ", count: 24)
    forecast.begin(full, mode: .phrases)
    forecast.merge(["first second third"])
    forecast.begin(String((full + "first ").suffix(120)), mode: .phrases)
    check(forecast.heads.contains("second"), "continuations survive rolling context limit")
    forecast.clear()
    print("Prediction paths, click, prefix ranking, left-hand silence and recovery passed")
    type(",;n you ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(!bar.visible && controller.nextPreview.visible, "automatic review keeps confident next words inline")
    tapThumb()
    tapShift()
    check(view.string == "can you " && !controller.nextPreview.visible, "one tap undoes a predicted word")
    clear()
    type("piuji ")
    tapShift()
    check(view.string == "piuji " && !controller.reviewing, "one tap restores literal keys")
    clear()
    type("ooulk  ")
    tapShift()
    check(view.string == "would ", "undo only the last cycle")
    clear()
    type("hillo ")
    send("", 60, .shift, .flagsChanged)
    send("H", 4, .shift)
    send("", 60, [], .flagsChanged)
    type("illo ")
    check(view.string == "hello Hello ", "capitalizing never triggers undo")
    clear()
    type("hi"); tapShift(); type("llo ")
    check(view.string == "Hello ", "tap Shift mid-word and continue")
    clear()
    type(","); tapShift(); type(";n")
    check(view.string == "Can" && controller.state.raw == ",;n", "capital on a mirrored punctuation key")
    tapShift()
    check(view.string == "can", "second Shift tap restores lowercase")
    tapShift(); type(" ")
    check(view.string == "Can ", "capital persists through Space")
    tapShift()
    check(view.string == ",;n ", "undo after a capital restores physical keys")
    clear()
    type("ooulk"); tapThumb(); tapShift()
    check(
        controller.state.final == "World" && controller.state.suggestions?.words.contains("World") == true,
        "capitalize a cycled word and suggestions")
    type(" ooulk ")
    check(view.string == "World would ", "capital does not carry over")
    clear()
    type("h"); tapShift(); send("", 51); type("hillo ")
    check(view.string == "hello ", "deleting a word clears capitalization")
    clear()
    type("hillo"); tapShift(); send("", 53)
    check(view.string == "hillo", "Escape preserves original keys")
    clear()
    type("hillo ")
    view.setSelectedRange(NSRange(location: 1, length: 0))
    tapShift()
    check(view.string == "hello ", "undo validates caret")
    clear()
    let decoder = Engine.shared.decoder!
    for _ in 0..<2 {
        type(";k;pyi.i ")
        check(view.string == ";k;pyi.i ", "a distant slip needs explicit confirmation twice")
        type(" ")
        check(view.string == "adaptive ", "offer adaptive for a two-key slip")
        type("h")
        clear()
    }
    type(";k;pyi.i ")
    check(view.string == ";k;pyi.i ", "editor corrections do not train the keyboard")
    clear()
    for _ in 0..<2 {
        type("ypinh  ")
        tapShift()
        type("h")
        clear()
    }
    type("ypinh ")
    check(view.string == "ypinh ", "undone choices never teach")
    clear()
    let duplicates = String(repeating: "we should get ready for our next meeting\n", count: 20)
    _ = Engine.shared.applyVocabulary(duplicates)
    let paths = decoder.invokeMethod("continuations", withArguments: ["we should "])!.toArray() as! [String]
    check(
        paths.first == "get ready for our" && paths.contains("try it") && paths.count == Set(paths).count,
        "duplicates cannot crowd out other continuations")
    let vocabulary = "Zerkalo\nmy word\nsend my work\nWould"
    check(Engine.shared.applyVocabulary(vocabulary), "apply changed vocabulary")
    check(!Engine.shared.applyVocabulary(vocabulary), "skip unchanged vocabulary")
    type("/iuk;lo ")
    check(view.string == "Zerkalo ", "saved name preserves case")
    clear()
    var personal = Composer(prefix: "hello ", oneHand: true)
    personal.append("ooulk")
    personal.consider(["world"])
    check(personal.final == "Would", "personal vocabulary outranks forecast")
    var contextual = Composer(prefix: "send my ", oneHand: true)
    contextual.append("oouk")
    check(contextual.final == "work", "long phrase beats a shared last word")
    contextual.consider(["word"])
    check(contextual.final == "work", "a forecast cannot displace a matching multiword phrase")
    contextual.consider(["word"], late: true)
    check(contextual.final == "work", "late context cannot change the selected word")
    check(Engine.shared.applyVocabulary(""), "removing vocabulary refreshes phrase index")
    check(
        decoder.invokeMethod("saved", withArguments: ["ooulk"])?.isString == false,
        "removed vocabulary no longer active")
    print(
        "Confidence, keyboard reveal, one-tap undo, practice-only learning, personal words and context passed")
    let screen = NSRect(x: -1600, y: -120, width: 1600, height: 1000)
    let anchor = NSRect(x: -25, y: -113, width: 1, height: 24)
    let frame = SuggestionBar.frame(size: NSSize(width: 260, height: 60), anchor: anchor, screen: screen)
    check(screen.contains(frame) && frame.minY > anchor.maxY, "panel clamps and flips above")
    clear()
    let originalAppearance = NSApp.appearance
    for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        NSApp.appearance = NSAppearance(named: appearance)
        let examples = ["perfect", "perfectly", "perfection", "piuji"]
        var width: CGFloat?
        for index in examples.indices {
            bar.show(
                Suggestions(words: examples, selected: index, original: 3), anchor: anchor, immediate: true
            ) { _ in }
            guard let row = bar.buttons.first?.superview else { check(false, "visible choices"); return }
            check(
                row.frame.height == 40 && (width == nil || width == row.frame.width), "stable row while cycling"
            )
            width = row.frame.width
            let literal = bar.buttons[3]
            check(
                literal.image != nil && literal.toolTip?.contains("As typed · piuji") == true
                    && literal.accessibilityLabel()?.contains("As typed") == true
                    && literal.frame.width == (index == 3 ? 61 : 40), "compact keyboard icon stays accessible")
            if index == 0 || index == 3, let image = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
                row.cacheDisplay(in: row.bounds, to: image)
                try? image.representation(using: .png, properties: [:])?.write(
                    to: URL(fileURLWithPath: "build/choices-" + name + (index == 3 ? "-selected" : "") + ".png")
                )
            }
        }
        let long = [
            "misunderstandings", "interoperability", "institutionalization", "uncharacteristically", "extra",
        ]
        let model = Suggestions(
            words: long, selected: 2, original: 3, next: ["together", "in", "preparation"],
            allowsDisclosure: true, expanded: true)
        bar.show(model, anchor: anchor, immediate: true, reviewing: true) { _ in }
        guard let row = bar.buttons.first?.superview else { check(false, "long word choices"); return }
        check(row.frame.height == 76 && row.frame.width <= 568, "bound panel width and height")
        let frames = bar.buttons.map { $0.frame } + [bar.disclosure!.frame]
        for (i, frame) in frames.enumerated() {
            check(
                row.bounds.contains(frame) && !frames.prefix(i).contains { $0.intersects(frame) },
                "long choices remain separate")
        }
        bar.hide()
    }
    NSApp.appearance = originalAppearance
    print("Suggestion layout, paging, keyboard selection, click and cancellation passed")
    clear()
    controller.state.settings.correction = .disabled
    type("hillo ")
    check(view.string == "hillo " && !view.hasMarkedText(), "disabled app bypasses composition")
    clear()
    check(controller.state.settings.correction == .disabled, "preserve app rule through shortcuts")
    controller.state.settings.correction = .careful
    type("puikijy ")
    check(view.string == "puikijy ", "careful mode requires an explicit selection")
    clear()
    type("hillo piuji ")
    check(view.string == "hello piuji ", "careful mode permits exact words only")
    clear()
    controller.state.settings.correction = .bold
    type(";k;pyi.i ")
    check(view.string == "adaptive ", "bold isolated repair")
    clear()
    controller.state.settings = Settings()
    controller.state.settings.prediction = .off
    controller.state.settings.cycleSpace = false
    controller.state.settings.undoShift = false
    controller.state.settings.useThumb = false
    controller.state.settings.panels = .manual
    type("ooulk")
    tapThumb()
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(!bar.visible && view.string == "would", "manual panel and disabled right Command")
    type(" ")
    tapShift()
    check(
        view.string == "would " && controller.forecast.heads.isEmpty && !send(" ", 49),
        "disabled predictions and shortcuts")
    clear()
    controller.state.settings.panels = .full
    type("hillo")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.14))
    check(bar.visible && bar.buttons.count == 3, "show full panel")
    clear()
    print("Typing preferences, app bypass and shortcut controls passed")
    controller.state.settings = Settings()
    controller.state.settings.hand = .left
    controller.state.settings.prediction = .phrases
    check(controller.state.physicalKeys("Hello world") == "Gessw wwrsd", "left mirror mapping")
    type("Gessw wwrsd ")
    check(view.string == "Hello world ", "left context and capitalization")
    check(send("", 51) && send("", 51) && view.string == "Hello worl", "left reopen and delete")
    type("d ")
    check(view.string == "Hello world ", "left resume")
    clear()
    type("gessw"); send("", 56, .shift, .flagsChanged); send("", 56, [], .flagsChanged); type(" ")
    check(view.string == "Hello ", "left Shift tap changes case")
    clear()
    type("gessw--gessw ")
    check(view.string == "hello--hello ", "left double hyphen")
    clear()
    type("gessw, wwrsd. ")
    check(view.string == "hello, would. ", "left punctuation")
    clear()
    type("qerfe ")
    check(view.string == "perfect ", "left completion")
    tapShift()
    check(view.string == "perfect ", "right Shift is inactive on the left")
    send("", 56, .shift, .flagsChanged); send("", 56, [], .flagsChanged)
    check(view.string == "qerfe ", "left Shift undo")
    clear()
    type("wwrsd")
    tapThumb()
    check(view.string == "would", "right Command is inactive on the left")
    send("", 55, .command, .flagsChanged); send("", 55, [], .flagsChanged); type(" ")
    check(view.string == "world ", "left Command cycles")
    clear()
    type("gessw"); check(send("", 53) && view.string == "gessw", "left Escape")
    clear()
    type("this is a normal test gessw ")
    check(view.string == "this is a normal test hello ", "two hands and back to left")
    clear()
    type("cab twr ")
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.16))
    check(controller.displayedNext == "take", "left next word")
    send("", 55, .command, .flagsChanged); send("", 55, [], .flagsChanged)
    check(view.string == "can you take ", "left Command accepts next word")
    clear()
    let personalEngine = controller.state.engine
    personalEngine.applyVocabulary("Zerkalo")
    type("zerdasw ")
    check(view.string == "Zerkalo ", "left custom vocabulary")
    personalEngine.applyVocabulary("")
    clear()
    controller.state.settings.hand = .right
    type("hillo ooulk ")
    check(view.string == "hello world ", "return to right hand")
    print("Left-handed composition, shortcuts, next words, punctuation and editing passed")
    clear()
    let scratch = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: scratch) }
    let store = ChoiceStore(settingsURL: scratch.appending(path: "settings.json"))
    let host = "studio.redducks.ZerkaloTests"
    do {
        var prefs = Settings()
        prefs.rules = [
            AppRule(id: host, name: "Test", correction: .balanced, prediction: .phrases),
            AppRule(id: "custom", name: "Custom", correction: .bold, prediction: .off),
            AppRule(id: "blocked", name: "Blocked", correction: .disabled, prediction: .phrases),
        ]
        prefs.rules[0].setLearning(true)
        let token = prefs.rules[0].learningSession
        let url = scratch.appending(path: "legacy.json")
        try! FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try! JSONEncoder().encode(prefs).write(to: url)
        prefs = try! Settings.read(from: url)
        check(prefs.rules[0].overrides == TypingOverrides(), "matching legacy rules inherit")
        prefs.correction = .careful
        prefs.prediction = .off
        prefs.addRule(id: "new", name: "New")
        prefs.rules[0].overrides = TypingOverrides(
            panels: .manual, hand: .left, smartCaps: true, learnedAssistance: false, useThumb: false,
            undoShift: false, symbolShortcut: false, cycleSpace: false)
        try! prefs.save(to: url)
        let custom = Settings.keyboard(for: host, from: url)
        check(
            custom.correction == .careful && custom.prediction == .off && custom.typingHand == .left
                && custom.panels == .manual, "resolved app settings")
        check(
            custom.smartCaps == true && !custom.useLearnedCorrections && !custom.useThumb && !custom.undoShift
                && custom.symbolShortcut == false && !custom.cycleSpace, "app flags")
        check(
            prefs.forApp("custom").prediction == .off && prefs.forApp("custom").correction == .bold
                && prefs.forApp("blocked").correction == .disabled, "preserve exclusions")
        prefs.rules[0].overrides = TypingOverrides()
        prefs.correction = .bold
        prefs.prediction = .phrases
        prefs.syncRules()
        check(
            prefs.rules[0].learningSession == token && prefs.forApp(host).typingHand == .right
                && prefs.forApp("new").correction == .bold && prefs.forApp("new").prediction == .phrases,
            "reset preserves session and follows defaults")
        prefs.rules[0].overrides?.correction = .disabled
        prefs.syncRules()
        prefs.rules[0].overrides = TypingOverrides()
        prefs.syncRules()
        check(!prefs.rules[0].isLearning && prefs.rules[0].feedbackID != nil, "no silent learning restart")
    }
    do {
        let testStore = ChoiceStore(settingsURL: scratch.appending(path: "fresh-client.json"))
        var prefs = Settings()
        prefs.prediction = .off
        prefs.useLearnedCorrections = false
        prefs.addRule(id: host, name: "Test")
        prefs.rules[0].setLearning(true)
        prefs.rules[0].overrides?.smartCaps = true
        prefs.addRule(id: "disabled.editor", name: "Disabled")
        prefs.rules[1].overrides?.correction = .disabled
        try! prefs.save(to: testStore.settingsURL)
        let connection = EditorConnection(store: testStore)
        func typeFirstWord(_ word: String) {
            for key in Composer.keys(for: word) + " " {
                let e = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: 0, context: nil, characters: String(key),
                    charactersIgnoringModifiers: String(key),
                    isARepeat: false, keyCode: key == " " ? 49 : 4)!
                check(connection.handle(e, client: view), "event before activation is handled")
            }
        }
        func accepted() -> Int {
            ChoiceStore.work.sync {}
            let data = try! testStore.read(prefs.rules[0].feedbackID!)
            return data.sessions.first?.totals.accepted ?? 0
        }
        view.identifier = NSUserInterfaceItemIdentifier("WebEditor")
        typeFirstWord("amazing")
        check(
            view.string == "Amazing " && accepted() == 1, "first event loads Smart Caps and an opted-in session"
        )
        check(connection.session(for: "other.editor")?.feedback == nil, "never transfer permission")
        check(
            connection.session(for: "disabled.editor")?.state.settings.correction == .disabled,
            "honor app exclusion")
        check(connection.session(for: nil) == nil && connection.current == nil, "unknown clients disconnect")
        clear()
        typeFirstWord("okay")
        check(view.string == "Okay " && accepted() == 2, "late client resolution reconnects")
        connection.invalidate()
        prefs.rules[0].setLearning(false)
        try! prefs.save(to: testStore.settingsURL)
        clear()
        typeFirstWord("amazing")
        check(view.string == "Amazing " && accepted() == 2, "reconnection rechecks consent")
        connection.invalidate()
        view.identifier = nil
        clear()
        print("Cold start, late editor identity, Smart Caps, session isolation and opt-out passed")
    }
    var rule = AppRule(id: host, name: "Test", correction: .balanced, prediction: .off)
    var config = Settings()
    config.useLearnedCorrections = false
    config.panels = .full
    func configureFeedback() {
        config.rules = [rule]
        try! config.save(to: store.settingsURL)
        controller.state.settings = config.forApp(host)
        controller.watchChoices(in: host, store: store)
    }
    func snapshot() -> ChoiceData {
        ChoiceStore.work.sync {}
        return try! store.read(rule.feedbackID!)
    }
    configureFeedback()
    check(controller.feedback == nil, "no default recording")
    rule.setLearning(true)
    configureFeedback()
    check(controller.feedback != nil, "enabled test rule")
    controller.watchChoices(in: "other.editor", store: store)
    check(controller.feedback == nil, "editor opt-in is isolated")
    configureFeedback()
    type("ooukl"); send("", 125, .option); type(" ")
    var data = snapshot()
    check(
        data.votes.count == 1 && data.sessions.first?.recent.first?.cycles == 1,
        "choice and timing saved together")
    check(
        data.sessions.first?.recent.first?.group.contains("words") == true
            && data.sessions.first?.totals.accepted == 1,
        "common group and acceptance")
    let json = try! String(contentsOf: store.file(rule.feedbackID!), encoding: .utf8)
    check(!json.contains("ooukl") && !json.contains("raw"), "no literal keys or draft")
    check(send("", 51) && snapshot().votes.isEmpty, "withdraw sample choice")
    clear()
    configureFeedback()
    let before = snapshot().sessions[0].totals.accepted
    type("hillo ")
    type("ooukl")
    controller.commitComposition(view)
    let live = snapshot().sessions[0]
    check(
        live.totals.accepted == before + 2 && live.recent.first?.steps.last?.action == .commit,
        "default and host commits show in activity")
    check(live.votes.isEmpty, "activity alone does not train")
    clear()
    var limited = ChoiceSession(id: UUID(), started: Date())
    for _ in 0..<120 { limited.record(ChoiceTrace(hand: .right, finished: true), replacing: nil) }
    check(limited.recent.count == 100 && limited.totals.accepted == 120, "bounded activity, full counts")
    // Older files may still have review metadata. They must retain ordinary
    // activity when loaded by the word-only keyboard.
    limited.reviews = [LegacyReviewEvent(outcome: .unchanged)]
    var legacyData = ChoiceData(sessions: [limited])
    legacyData = try! JSONDecoder().decode(ChoiceData.self, from: JSONEncoder().encode(legacyData))
    legacyData.prune(now: ChoiceData.hour + 24)
    let legacy = legacyData.sessions[0]
    check(legacy.reviews?.isEmpty == true, "old review metadata expires normally")
    check(legacy.totals.accepted == 120, "activity survives a round trip")
    clear()
    rule.setLearning(true)
    configureFeedback()
    type("ooukl ")
    let first = snapshot().sessions[0]
    check(
        first.recent.first?.steps.last?.action == .space && first.recent.first?.group.isEmpty == true,
        "ordinary accepts appear immediately without text")
    check(snapshot().votes.isEmpty, "default Space is not evidence")
    check(send("", 51), "reopen word")
    send("", 125, .option); type(" ")
    data = snapshot()
    check(
        data.votes.count == 1 && data.sessions.first?.totals.revisited == 1
            && data.sessions.first?.totals.accepted == 1,
        "reopening replaces the prior result")
    check(
        data.sessions[0].correctionVotes?.values.first == 1
            && data.sessions[0].recent.first?.resolution == .replaced,
        "quick correction adds one reversible point")
    var assisted = Settings()
    data.apply(to: &assisted)
    check(
        assisted.practiceCounts?["Right"]?.readingVotes?.values.first == 2
            && assisted.activeProfile?.readingVotes?.isEmpty != false, "one correction alone cannot promote")
    check(
        send("", 51) && snapshot().votes.isEmpty && snapshot().sessions[0].correctionVotes == nil,
        "reopen reverses the vote")
    check(
        controller.state.suggestions?.words.prefix(2).elementsEqual(["words", "works"]) == true,
        "put alternate reading before literal")
    for _ in 0..<5 { send("", 51) }
    check(
        snapshot().sessions[0].recent.first?.resolution == .deleted && snapshot().votes.isEmpty,
        "erased word closes interaction")
    type("hillo ")
    send("", 51); type(" ")
    check(snapshot().sessions[0].recent.first?.resolution == .kept, "kept after reopen")
    type("ooukl ")
    send("", 51)
    type("a")
    check(snapshot().sessions[0].recent.first?.resolution == .ended, "switch to ordinary typing closes a retry")
    clear()
    var timing = ChoiceSession(id: UUID(), started: Date())
    for ms in [500, 800, 123798] {
        timing.record(ChoiceTrace(hand: .right, elapsedMS: ms, finished: true), replacing: nil)
    }
    check(timing.typicalMS == 650, "recent median excludes long pauses")
    clear()
    for _ in 0..<3 {
        type("ooukl"); send("", 125, .option); type(" "); clear()
    }
    check(snapshot().votes.values.first == 3, "three independent choices")
    configureFeedback()
    type("ooukl ")
    check(view.string == "works ", "assistance off preserves ranking")
    clear()
    config.useLearnedCorrections = true
    configureFeedback()
    type("ooukl ")
    check(view.string == "words ", "assistance uses local choices on next activation")
    clear()
    var expired = snapshot()
    expired.prune(now: ChoiceData.hour + 24)
    check(
        expired.sessions.allSatisfy({ $0.recent.isEmpty && $0.reviews?.isEmpty != false })
            && !expired.votes.isEmpty, "one day limit")
    expired.prune(now: ChoiceData.hour + 721)
    check(expired.votes.isEmpty, "old preferences expire")
    let prior = snapshot()
    rule.setLearning(false)
    config.rules = [rule]
    try! config.save(to: store.settingsURL)
    type("ooukl"); send("", 125, .option); type(" ")
    check(snapshot() == prior, "session cannot write after opt-out")
    clear()
    check(prior.sessions.count == 2, "split sessions")
    let key = prior.votes.keys.first!
    try! store.change(rule.feedbackID!) { data, _ in data.sessions[0].vote(nil, replacing: key) }
    configureFeedback()
    type("ooukl ")
    check(view.string == "works " && snapshot().votes[key] == 2, "one edit retracts a learned ranking")
    clear()
    try! store.change(rule.feedbackID!) { data, _ in data.sessions.removeFirst() }
    check(snapshot().sessions.count == 1 && snapshot().votes.isEmpty, "delete only selected session")
    rule.setLearning(true)
    rule.learningStarted = Date().addingTimeInterval(-86401)
    configureFeedback()
    type("ooukl"); send("", 125, .option); type(" ")
    check(snapshot().sessions.count == 1 && snapshot().votes.isEmpty, "automatic stop")
    print("Learning sessions, timing, ranking, undo, opt-out, edit, delete and expiry passed")
    print(
        "Native marked text, commit, hand changes, shortcuts, corrections, Escape, selection and deletion passed"
    )
}
