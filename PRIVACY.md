# How to audit Zerkalo’s data use

The Mac app and keyboard run without an account or an internet connection. Neither sends typing data to Red Ducks Studio. You can review the [public explanation](https://zerkalo.ai/privacy) alongside the implementation below.

## Follow a word

1. macOS sends input events to [the active input method](keyboard/main.swift). It passes through events while macOS reports secure input. Use your usual input source in password fields and terminals.
2. [The composer](engine/Core.swift) calls the [bundled decoder](engine/engine.js) through JavaScriptCore. It uses up to 120 characters of recent words for context. Next words come from the phrase index. The keyboard does not call a generative model for continuations.
3. [Editing history](keyboard/Recent.swift) temporarily holds recent choices to support corrections. The keyboard can check up to 24 UTF-16 units before the cursor for an existing word prefix or a sentence boundary. Sentence boundaries help detect a switch back to one hand even with Caps off. It keeps only an eligible prefix in memory for the current edit and recent undo history. The prefix helps rank suggestions. Only the marked suffix changes. Shift–/ can check one preceding UTF-16 unit for a letter when the editor has already committed a word. This check does not store the character. The keyboard does not save a keystroke stream or draft from other apps. During a per-app learning session it saves [suggestion interactions](keyboard/Feedback.swift) and common word-choice counts. **Add word** saves the spelling and the displayed phrase unless you deselect the phrase. The receiving editor gets the text you enter and controls what it saves or syncs.
4. [Practice input](app/main.swift) runs in the active practice window. [The session](app/Session.swift) handles reports and [the profile builder](app/PracticeLearning.swift) learns from practice. [Model details](MODEL.md) describe which examples count.

## Word corrections

Corrections run locally on the word or punctuation being entered. Zerkalo does not run background sentence reviews or send your writing to a generative model.

## Inspect local storage

These paths are relative to `~/Library/Application Support/`. Historical folder names keep existing users’ files accessible.

| Location | Contents | Controls |
| --- | --- | --- |
| `FoldPractice/writing.txt` | Personal words and sample phrases you supply | Edit or remove entries in Dictionary |
| `Zerkalo Keyboard/settings.json` | Preferences, per-app rules, practice counts and correction patterns by hand | Typing → Learn from Practice controls training. Learned assistance controls use. Reset learning requires typing `RESET` to clear both hands |
| `Zerkalo Keyboard/Choices/` | Per-app learning sessions with counts, common dictionary IDs, timing and recent suggestion actions | Keyboard → Learning sessions. Stop, change a choice, remove votes or delete a session |
| `Zerkalo Lab/Tests/Free recordings/` | Optional Free typing recordings, including deleted input, key events, timings and suggestions | Practice → Free typing → Record keys. Pause or leave to stop. Delete files in Finder |
| `Zerkalo Lab/Tests/` | Optional guided reports with exercise text, individual keys, timings, suggestions, settings and outcomes | History → Open folder, then delete unwanted files in Finder |

macOS preferences also hold interface choices such as the selected exercise collection and whether to save completed tests. Turning off saving leaves existing reports in place. Removing the app leaves these local files intact.

**Learn for 24h** starts a session in one chosen app. It stops after 24 hours, when you switch it off or when corrections are disabled for that app. Turning corrections back on leaves learning off. Sessions keep summary statistics and word-choice counts for up to 30 days from the start. Up to 100 recent interactions per session include ordinary one-handed commits, suggestion ranks, timings and sometimes common word alternatives for manual selections. Ordinary commits do not store the spelling. A reopened word can record an outcome such as kept, replaced, deleted or saved to Dictionary. Explicit corrections within the quick-retry window may also contribute an extra point to the same dictionary IDs. Older versions may have stored up to 100 sentence review events per session. Those events contain no sentence text, original keys or replacement words and expire within 24 hours. Expired data is filtered on read and removed on the next write or maintenance pass. The Mac app runs maintenance at launch and hourly while open. Deleting a session removes its counts and activity. Reset learning clears all sessions. Dictionary entries are independent.

Free typing text normally remains in the current session until cleared or quit. Starting [Record keys](app/FreeRecording.swift) saves the events in the focused Free typing window until you stop, pause or leave it. These files stay on disk until deleted. If learning is enabled, confirmed corrections and explicit word choices can contribute counts. Preferences between common words store dictionary IDs for the chosen word and the preceding word or start marker. Anyone with the dictionary and settings can recover those word pairs. Copying puts text on the system clipboard. Exporting from Results writes a file you choose and can include drafts and personal suggestions. Check reports before sharing. Your own backup and sync tools may keep copies.

## Outside the app

The website host processes page and download requests. Support email contains what you send. The [website](site/) and [maintainer distribution scripts](release/) run separately from the installed keyboard. Local evaluation tools can read saved practice reports only when you run them. Use synthetic examples for public issues and tests.
