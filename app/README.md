# Practice, Results and History

Zerkalo opens to **Typing** under **Keyboard**. To practice, choose **Practice**, **Results** or **History** under **Lab**. The **Keyboard** section manages typing preferences, your dictionary, app rules and learning sessions. From the repository root, run `make app` to build the complete app in `build/Applications/Zerkalo.app`.

Click **Zerkalo active** at the bottom of the window to switch to another enabled keyboard. Click **Zerkalo inactive** to switch back. The menu also opens macOS Keyboard Settings.

## Add a word

In Guided, Free typing or another app, tap Command on your typing side past the last suggestion to highlight **Add word**. Press Space to open the spelling field or tap Command again to wrap to the first word. You can also click **+** or press Tab and then tap Command. Type one word with both hands, using up to 48 letters A–Z. Tap Command again, press Return or click **Save** to replace the draft and add the exact spelling to Dictionary. Escape keeps the old draft. The **+** stays available on active word panels, including single capitals and acronyms.

When the keyboard has context, **Save** also adds a phrase with up to three preceding words. The panel previews the context. Press Tab while editing to save just the spelling. Both lines are editable in Dictionary.

## Learning sessions

In **App rules**, click the app name to override individual Typing defaults. Switch on **Learn for 24h** in its row to start learning. Click the countdown to open that app’s sessions. **Keyboard → Learning sessions** shows the app icon, a session picker when there are multiple sessions, and a live Activity list. Eligible one-handed commits appear without saving the typed text. Hover over an entry for timing and ranks. The bar shows time up to three seconds. Median time covers recent completed words, excluding next-word accepts and times over ten seconds. Backspace reopens the word with its current spelling selected. The next tap of Command favors an exact alternative over the literal keys. **Choices** shows each picked word in bold, beside its previous word when available. The keycaps show how to type it with that hand. Hover over a row to see other words that share those keys. Each pick counts once, even if it hasn’t affected suggestions yet. Stop learning, then use the row’s menu to change or remove a pick. **Delete session** also withdraws all its votes. Changes take effect when you refocus the editor. **Typing → Learned assistance** controls use separately and can be overridden per app.

## First launch

The [welcome sheet](Welcome.swift) uses the same hand mapping as the keyboard. Choose a hand, type or click each highlighted key and press Space. The example stays separate from your scores, History and correction profile. Open **Zerkalo → Welcome to Zerkalo** to replay it. Existing users who already configured the keyboard skip it automatically.

## Guided practice

Guided practice opens in **Adaptive** with two related sentences. Use the collection and length menus above the passage to choose one, two or four sentences, shuffle all 200 sentences, or pick Everyday, Messages, Work or Stories. The arrow loads another passage. On the results screen, **Next test** (Return) starts a fresh passage and **Try again** (Command–Return) repeats the same text. Choose **Exercises** in the Practice header to browse drills.

Adaptive favors missed and corrected words, keys you confused, and pauses between letters. Clean attempts reduce those weights. Only completed guided tests contribute. If saving is enabled, Lab reads up to twelve recent completed reports on launch. Otherwise it adapts within the current session. All exercise text comes from the bundled library. Practice stays on your Mac. When **Learn from Practice** and **Save completed tests** are enabled, the app uses saved guided tests to update keyboard preferences for repeated slips. See [Practice learning](../MODEL.md#what-changes-with-practice).

## Start a session

Click anywhere in the passage, choose **Start test** in Guided or **Start** in Free typing, or click a letter on the on-screen keyboard. Command–Return starts, pauses or resumes practice. The caret follows your current word. In Guided, the next keys appear above the passage and correct prefixes follow the target spelling. In Free typing, gray text after the caret previews a completion or next word. Use the expand button above the passage to hide the keyboard and enlarge the passage. The copy button copies the current exercise through the draft, excluding suggestions and upcoming words.

Use the hand selected in **Keyboard → Typing**. For “hello” type **hillo** with your right hand or **gessw** with your left, then press Space. The practice window accepts the selected half of US QWERTY, on-screen keys, Space, Backspace, Escape and the selected hand’s Command and Shift shortcuts. Click a suggestion near the current word or cycle with the selected Command key or Option–Down. Click the page number to see more choices. The first tap cycles any visible Lab choices. Space accepts the highlighted reading. The last word stays below the keyboard. Backspace can reopen earlier words.

The last guided word usually finishes automatically once the expected key count is reached, even on a miss. There’s one exception. If you pressed the exact keys for the target and a different word ranks first, Practice outlines the target and waits for a choice. For example, `,;mi` can mean “came” or “cave”. Tap Right Command to cycle or click “cave”, then press Space. This keeps the decoder’s first guess measurable. Pressing Space on a different word still finishes the exercise.

For automatic finishes, you have 0.6 seconds to edit a match and 1.2 seconds to edit a mismatch. This grace period is excluded from automatic results. Use **Finish**, Return or Space to finish earlier or submit a shorter word. The first guess is retained when you reopen a word. Choose **Edit last word** to revise it or **Try again** to start another run. **This test** shows the latest completed exercise. **Full session** combines all attempts. Select **Results** to see session attempts. Select any attempt to see individual key timings, candidate lists and confidence. In Free typing, select **Review word → Set target** to label what you meant. You can also open earlier attempts in Results. Practice offers new exercises based on missed or edited words.

## Read your results

**Results** compares the default reading at commit time with the accepted reading and intended word. A corrected guess can score as a miss on the first measure and a hit on the second. A word without an intended target contributes to speed and key savings only.

The speed chart plots cumulative WPM and raw WPM against active typing time. Both count five output characters per word, including spaces, and exclude pauses. Raw WPM counts all accepted words. WPM excludes words that missed their targets. Unlabeled words count in both. Hover for details or click a point to see the word trace. Short tests mark misses with crosses and up to four labels. Full sessions and tests over 40 words show the lines alone until you hover. Guided results open on **Missed** when any final words were incorrect. Use **All words** for the full list or **Recovered** for corrections after a wrong guess or deletion. The practice button starts a drill with up to five distinct missed or recovered targets. Runs shorter than one second show no rate. Savings count the positive difference between the accepted text with its space and the number of recorded actions for that word. Trouble spots count the intended key at the first mismatch on each attempt, including corrected slips. Suggestion selection and Backspace interrupt the measurement of pauses between letters. These are practice metrics. The Lab uses the shared decoder, vocabulary and global preferences in a separate process. The app updates a local correction profile for use by the keyboard. When correction is off, practice uses Balanced.

**Word accuracy** measures how many accepted words matched the passage. **Key accuracy** compares the keys you typed with the mirrored keys for your chosen hand. It ignores case, shortcuts, spaces and whole-word predictions. On the right-hand layout, Shift + ; starts a capital A. Tap Shift on your typing side during a word to toggle its first letter’s case. After Space, the same tap undoes a change.

Each missing, extra or substituted key costs one miss. Each erased letter counts as an extra attempt. Backspace itself is free. If a correct prefix becomes the intended word through completion, the suggested ending earns no credit and incurs no penalty. A skipped initial in “should” scores five of six keys. “Save” and “same” use identical keys, so choosing the wrong one still earns all four keys. Scores combine the counts across guided words, giving each key equal weight.

## Numbers and punctuation

In Free typing, you can keep typing after two hyphens or an em dash without a space. Practice keeps both hyphens. To insert an em dash directly on a US keyboard, press Option–Shift–Hyphen.

In Free typing, click **123** or tap the Option key on your typing side while the passage is active. The smaller legend on each key shows what to press. Tap Shift on the same side for more symbols. Tap Option again to return to letters, or press Space to finish a number. Backspace reopens the word with its punctuation intact. Words containing numbers or marks are excluded from correction training.

## History and replay

Open **History** to search all saved tests by word or passage. Select a year or month to narrow the list. History and Attempts show 12 entries per page. Click the page number to jump. Newest tests appear first.

The chart shows word and key accuracy or **WPM**. When matches span several months and more than one page, points show average test scores by month. With more than 24 months of data, points show yearly averages. Select a point to narrow the list to that period. For a single month or page, points show individual tests on the current page in chronological order. Hover for values. Older reports use the key events they recorded, with the original files left intact. Click an individual point or row to review the test. **Try again** loads that passage and compares your speed with the selected run when both have a timed score. A paused exercise stays intact while browsing. Selecting a replacement asks before discarding unfinished work.

Select a word in History or Results to replay its recorded steps. Press play, drag the slider or click a row. Playback compresses long pauses and slows rapid key sequences for readability. The listed millisecond timestamps are unchanged. The replay uses the stored decoder steps, which can include automatic commits and edits. It does not inject keystrokes into other apps.

When the same slip appears in multiple tests among the last twelve, History offers a drill starting with that word. **Exercises → Practice a key** lets you pick any of the fifteen keys for your hand for eight words using that key. The keycap pairs its physical key with the letter on the opposite side. Drill words come from a bundled vocabulary and the selected target.

The keyboard guide uses a US MacBook layout. The shaded keys belong to your typing hand. Pressing a key lights it up and gives its mirror a softer highlight. Hold Shift for an initial. For a shared letter key, release Shift and tap Command to choose its mirror. Repeat for each letter of an acronym. See [Capital letters](../docs/typing.md#capital-letters).

## Learning in Free typing

**Typing → Learned assistance** applies patterns from your practice history. Leave it off with **Learn from Practice** on to measure your typing without personalized corrections. This also applies to the system keyboard when you focus an editor.

With **Typing → Learn from Practice** on, the counter next to the word count tracks corrections from this run. Pick a suggestion and press Space, fix a single mistyped letter with Backspace, or label an attempt in **Review word**. An exact word, a guess accepted without a correction, an ambiguous edit or a word containing an opposite-hand letter cannot teach a new slip. You can reopen a word with Backspace to withdraw its contribution. Select the counter to preview personalization without leaving your draft. Picking between common exact readings three times in the same context can teach a word preference.

A recurring substitution or missed repeat takes three examples to activate in this mode. The counts stay in keyboard settings on this Mac. You do not have to save or export anything. See [How Zerkalo learns](../MODEL.md).

## Record a Free typing session

Click **Record keys** in Free typing and confirm. Zerkalo saves the physical keys and actions in its focused typing window, including edits, candidate lists, acceptance and timings. Stop with **Stop recording**, pause or leave the window. The folder button reveals your latest file in Finder. Recordings stay in `~/Library/Application Support/Zerkalo Lab/Tests/Free recordings/` until you delete them.

## Session privacy

Practice input is handled only inside the active Lab window after you start or resume an exercise. Leaving the page or window pauses the exercise. The Lab requires no global input monitoring. The active session remains in memory until cleared or quit.

Turn on **Save completed tests** in History or click **History off** in the Guided practice header. Learn from Practice works independently of report saving. Editing the last word updates the original report once you finish again. A retry creates a separate report. Zerkalo writes a separate detailed JSON file after each guided completion, including retries, to `~/Library/Application Support/Zerkalo Lab/Tests/`. **Open folder** reveals those files. Reports contain the exercise, word outcomes, practice keys, timings, suggestions, corrections and relevant decoder settings. Guided steps include available phrase predictions. Older reports can also include next words added by the on-device model. Each saved test also includes a chronological list of practice letters, supported punctuation and practice actions (including ignored opposite-hand letters and corrections), measured in milliseconds of active time from the first input. Automatic saving excludes free typing, unfinished drafts and input outside the Lab. Files remain until deleted in Finder, including after you clear the session or turn automatic saving off. The Lab does not upload them. The Lab asks before leaving an unfinished test or draft. At 500 attempts the Lab lets the current guided test finish, then asks you to choose **Results → New session**. This leaves saved History intact. After 256 actions on one word you can still submit it or delete letters.

Use **Export** to save a local JSON report with raw practice keys, relative times, previews, candidates, targets and outcomes. On the results screen, **This test** exports only that test. **Full session** includes all attempts and the current draft. Suggestions may include personal dictionary entries. Review it before sharing. Clearing the session leaves any exported file in place.
