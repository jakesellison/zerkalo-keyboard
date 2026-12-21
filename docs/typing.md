# Typing with Zerkalo

## Install and update

The [Mac public beta](https://zerkalo.ai/#mac) requires Apple silicon and macOS 26 or later. See [installation and download verification](https://zerkalo.ai/support#install).

1. For an update, switch to your usual input source and quit Zerkalo with Command–Q.
2. Unzip the download, move Zerkalo to Applications and open it. [Practice](../app/README.md) works without installing the keyboard.
3. For typing in other apps, click **Set up keyboard** at the top of Typing or choose **Zerkalo → Keyboard Setup**. Choose **Install Keyboard** or **Update Keyboard**. Click **Register Keyboard** if offered.
4. In **System Settings → Keyboard → Text Input → Edit**, click **+**, search for Zerkalo under English and add it. Select Zerkalo in the menu bar input menu. Keep your usual keyboard available.
5. If a source is missing or an older version is still running, save your work, log out and back in.

To uninstall, switch to your usual input source and remove Zerkalo in Keyboard settings. Quit Zerkalo. In Finder, remove only Zerkalo.app from Applications and `~/Library/Input Methods/`. Log out and back in. [Local preferences and practice files](../PRIVACY.md) remain on your Mac.

If Zerkalo can’t read your settings, the keyboard passes input through so a damaged file cannot override an app exclusion. Use **Show in Finder** to locate `settings.json`, restore a working copy and click **Try again**. Switch away from Zerkalo and back to reload the keyboard. Moving the file aside starts fresh with default settings, so recreate any exclusions before enabling Zerkalo again.

## First words

Choose **Typing → Typing hand**. In Free typing or a compatible editor, try the keys below and press Space after each word.

| Word | Right hand | Left hand |
| --- | --- | --- |
| hello | `hillo` | `gessw` |
| world (after hello) | `ooulk` | `wwrsd` |

The right-hand keys `, . ; /` can stand for C, X, A and Z. Zerkalo detects which keys you use. Typing on the opposite side pauses suggestions. Keep your usual input source for passwords, terminals and editors that handle text differently.

To type a dash between words, enter two hyphens directly after the first word and keep typing. The editor decides whether to turn `--` into an em dash. On a US keyboard, Option–Shift–Hyphen inserts an em dash directly. A standalone option such as `--help` stays literal.

If you skip a letter inside a word, Balanced and Bold can offer a dictionary match in the second slot. Try `lomoni` on the right or `swvwbe` on the left. Tap Command on your typing side to highlight **someone**, then press Space. With On demand, tap Command once to show the choices first. Pressing Space alone still accepts the original default. Recovery works with learning off.

## Shortcuts

When you switch back to one hand at the beginning of a sentence, Zerkalo checks for common short words. For example, `ko` on the right or `dw` on the left can start “Do you”. With Caps off, you get “do”. Press Escape to keep the original keys.

If the keyboard still thinks you’re typing with both hands, tap Command on your typing side while the word is underlined. For two or more keys with alternatives, the first tap reveals the one-handed reading. Tap again to cycle, then press Space to accept.

Tap modifiers on the side you selected. The app receiving text must forward modifier taps.

| Action | Keys |
| --- | --- |
| Accept the current choice | Space |
| Show more choices or cycle them | Command, or Option–Down |
| Keep the original keys | Escape before Space |
| Change the previous word | Press Space again within two seconds |
| Insert a literal second space | Shift–Space |
| Toggle the initial capital | Shift while the word is underlined |
| Type a capital letter | Hold Shift and press its key. Release Shift, then tap Command to choose the other letter. |
| Restore the original after a correction | Shift within two seconds of Space |
| Accept the gray next word | Command when a next word appears |
| Reopen the previous word | Delete its trailing space |

Backspace removes one visible character at a time. If you shorten **perfect** to **perfe**, Space keeps **perfe**. Choose **perfect** in the refreshed suggestions to restore it. When you hold Backspace, the suggestions return after you stop.

The keyboard icon means **As typed**. Hover over it to see the original keys. If Space saves those keys, press Backspace to return to the draft and its suggestions. For example, on the right, `yypoj` previews as “typoj”. After Space, press Backspace once to see “typoj” again and once more to remove the extra “j”. Press Space to keep “typo”. Escape keeps the original keys.

Two words can differ by just the last letter and still share every key. Try `mokil` with your right hand or `vwdes` with your left. In Adaptive, choose **model** or **modes** by clicking the word or tapping Command on your typing side. Space accepts the highlighted choice. If only the last letter is underlined after Backspace, the keyboard changes just that letter. Editors that don't supply the beginning of the word can show the two letters instead.

A gray ending completes the word you’re typing. Press Space to accept the entire word or keep typing to change it. For example, `piuji` can show “perfe” with a gray “ct”. In editors that do not report the cursor position reliably, the suggestion panel shows the choice instead.

A separate gray word after Space comes from a matching phrase. Tap Command on your typing side to insert it, or keep typing to ignore it. **Typing → Next words → Off** hides these predictions. Corrections to the current word still work.

### Capital letters

For a name or sentence, hold Shift for the first key and keep typing normally. You can also tap Shift while a word is underlined to change its first letter’s case.

For initials, use Shift on each key. The printed letter comes first. Release Shift and tap Command on your typing side to switch to the mirror, then continue with the next letter or press Space. On the right, Shift + Y gives **Y**, and Command switches it to **T**. Option–Down works when the Command shortcut is off.

Set **Typing → Word corrections → Caps** to Standard or Strong to capitalize the start of a document, a new line or a sentence after a period, question mark or exclamation point. Tap Shift to override the initial. Caps also capitalizes standalone “i” and, with Punctuation enabled, expands “im” to “I’m”. Keep typing to make a longer word such as “is”. Press Escape to keep your original keys. With the right hand, Shift–/ directly after a committed word favors **?** when the editor can confirm the preceding letter. If both choices appear, tap Right Command to choose **Z**. After a space, Shift–/ still starts a word with **Z**. Caps starts off and works independently of learning.

With Punctuation enabled, Zerkalo restores omitted apostrophes in clear contractions such as “you’re”, “they’ve” and “doesn’t”. Words such as “its”, “were” and “lets” keep their spelling. Escape restores the keys you pressed.

At the beginning of a word or while spelling capitals, Shift with `;`, `,`, `.` or `/` gives **A**, **C**, **X** or **Z** on the right. Escape restores the original symbols. After an ordinary word these keys still type punctuation.

## Word corrections

Choose **Typing → Word corrections** to set Caps, Punctuation and Typos independently. Standard Caps handles sentence starts and “I”. Strong also recognizes a short “i” or “im” before the keyboard knows which hand you’re using. Standard Punctuation restores clear apostrophes. Strong can turn a period into a question mark for direct questions such as “Where are you.”

With Balanced or Bold corrections, Standard Typos can fix swapped letters when you finish the word. Strong also checks for a missing repeat when two letters share a key. Zerkalo leaves earlier words in place as you type.

When you continue an existing word, Zerkalo checks up to 24 UTF-16 units before the cursor for its beginning. If the editor supplies a complete prefix, suggestions show the whole word. Space replaces only the underlined part. If the editor can’t provide that context, Zerkalo uses the new keys alone.

## Settings

**Typing** controls corrections, next words, panel visibility and shortcuts. Careful prioritizes exact matches, Balanced handles common mistakes, and Bold allows more repairs. New apps follow **Typing** automatically.

In **App rules**, click an app’s name to change just its typing hand, corrections, next words, suggestion panel, word corrections, learned assistance or shortcuts. **Default** follows future changes in Typing. **Use defaults** clears all overrides for that app and keeps its history. Turning corrections **Off** bypasses the keyboard there and ends any active learning session.

Every open draft panel includes **+**, even for one letter or an acronym. Click it, or tap Command on your typing side past the last suggestion to **Add word**, then press Space. Type the intended spelling with both hands, such as **VM**, and tap Command or Return to save and replace the draft. Escape cancels. The checked line shows the preceding words that will be saved with it. Press Tab to skip that phrase.

If a final key looks like punctuation, tap Command to reveal the choices. When you’re editing only the end of a word, the existing prefix stays in place. Type just the ending.

**Dictionary** accepts personal words and sample phrases. Names keep their capitalization. A single word on a line sets a default. For words that share keys, put example phrases on separate lines. For example, `lets go` favors “lets” at the start, `okay lets` favors it after “okay”, and `two sets` favors “sets” after “two”. Both readings stay available. Remove the examples to restore the usual ranking. The input menu’s **Edit Personal Words** command opens the same file. See [how learning works](../MODEL.md) and [how to clear saved data](../PRIVACY.md).

**Typing → Suggestion panel** changes how often you see alternatives. Adaptive shows close calls such as “would” and “world”. Always shows the list whenever possible. On demand waits for a tap of Command on your typing side. Editing can still show choices. The setting leaves the Space default unchanged.

**App rules → Learn for 24h** starts a local learning session for one app. Click the remaining time or open **Keyboard → Learning sessions** to inspect what counted, stop the session, change or remove choices, or delete the session. Learn more about [what is stored](../PRIVACY.md).

In **Typing**, turn **Learn from Practice** on to build a profile from Practice. Turn **Learned assistance** off to keep practicing without applying that profile. Standard corrections and personal dictionary entries still work. Choose **Learned patterns → Preview** to see how the same slip affects several example words. The highlighted key marks the slip. A word-specific omission only applies to the word shown. Switch hands in the preview without changing how you type. You can also open this comparison from the learning counter in Free typing.

To permanently clear both hands, choose **Typing → Reset learning → Reset…**, type `RESET` and click **Reset learning**. This leaves your dictionary, saved History and settings intact. Past tests won’t repopulate the profile. To pause assistance without losing your profile, switch off **Learned assistance**.

## Numbers and punctuation

Tap and release **Right Option (⌥)** by itself to see the key map. In left-hand mode, use **Left Option**. You can also click a symbol in the map. In **Practice → Free typing**, click **123** to try it. You can disable the Option shortcut in **Typing → Shortcuts**.

| Right hand | Left hand | Output |
| --- | --- | --- |
| `Y U I O P` | `Q W E R T` | `1 2 3 4 5` |
| `H J K L ;` | `A S D F G` | `6 7 8 9 0` |
| `N M , . /` | `Z X C V B` | `! ' , . ?` |

- Tap **Shift** on the same side to cycle through two more pages of symbols and back to digits. Press a mark to insert it and return to letters.
- Digits keep the pad open. Periods, commas, colons, slashes and hyphens between digits return you to the digits page. **Space** adds a space and closes the pad. **Option** or **Esc** closes it without inserting anything.
- With your right hand, tap Option and type `yu.i` for **12.3**. Type `hillo`, tap Option and press `n` for **hello!**. For **doesn't**, type `koilny` and press Space. Zerkalo supplies the apostrophe. You can also type `koiln`, tap Option, then type `my` and press Space.
