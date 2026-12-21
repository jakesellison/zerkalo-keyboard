# How to audit Zerkalo’s data use

The Mac app and keyboard run without an account or an internet connection. Neither sends typing data to Red Ducks Studio. You can review the [public explanation](https://zerkalo.ai/privacy) alongside the implementation below.

## Follow a word

1. macOS sends input events to [the active input method](keyboard/main.swift). It passes through events while macOS reports secure input. Use your usual input source in password fields and terminals.
2. [The composer](engine/Core.swift) calls the [bundled decoder](engine/engine.js) through JavaScriptCore. It uses up to 120 characters of recent words for context. With **Phrases + AI**, it can ask Apple’s on-device model for continuations. Choose **Typing → Next words → Phrases** to use local phrase matching alone.
3. [Editing history](keyboard/Recent.swift) temporarily holds recent choices to support corrections. When replacing a single letter after Backspace, the keyboard can ask the editor for up to 24 UTF-16 units before the cursor to label the two possible endings. Only the marked letter changes. With Smart Caps enabled, Shift–/ can check one preceding UTF-16 unit for a letter when the editor has already committed a word. This check does not store the character. The keyboard does not maintain a disk log of typing in other apps. The receiving editor gets the text you enter and controls what it saves or syncs.
4. [Practice input](app/main.swift) runs in the active practice window. [The session](app/Session.swift) handles reports and [the profile builder](app/PracticeLearning.swift) learns from practice. [Model details](MODEL.md) describe which examples count.

## Inspect local storage

These paths are relative to `~/Library/Application Support/`. Historical folder names keep existing users’ files accessible.

| Location | Contents | Controls |
| --- | --- | --- |
| `FoldPractice/writing.txt` | Personal words and sample phrases you supply | Edit or remove entries in Dictionary |
| `Zerkalo Keyboard/settings.json` | Preferences, per-app rules, practice counts and correction patterns by hand | Typing → Learn from Practice controls training. Learned assistance controls use. Reset learning requires typing `RESET` to clear both hands |
| `Zerkalo Lab/Tests/` | Optional guided reports with exercise text, individual keys, timings, suggestions, settings and outcomes | History → Open folder, then delete unwanted files in Finder |

macOS preferences also hold interface choices such as the selected exercise collection and whether to save completed tests. Turning off saving leaves existing reports in place. Removing the app leaves these local files intact.

Free typing text remains in the current session until cleared or quit. If learning is enabled, confirmed corrections and explicit word choices can contribute counts. Preferences between common words store dictionary IDs for the chosen word and the preceding word or start marker. Anyone with the dictionary and settings can recover those word pairs. Copying puts text on the system clipboard. Exporting from Results writes a file you choose and can include drafts and personal suggestions. Check reports before sharing. Your own backup and sync tools may keep copies.

## Outside the app

The website host processes page and download requests. Support email contains what you send. The [website](site/) and [maintainer distribution scripts](release/) run separately from the installed keyboard. Local evaluation tools can read saved practice reports only when you run them. Use synthetic examples for public issues and tests.
