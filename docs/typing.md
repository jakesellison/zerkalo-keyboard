# Typing with Zerkalo

## Install and update

The [Mac preview](https://zerkalo.ai/#mac) requires Apple silicon and macOS 26 or later. See [installation and download verification](https://zerkalo.ai/support#install).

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

Two words can differ by just the last letter and still share every key. Try `mokil` with your right hand or `vwdes` with your left. In Adaptive, choose **model** or **modes** by clicking the word or tapping Command on your typing side. Space accepts the highlighted choice. If only the last letter is underlined after Backspace, the keyboard changes just that letter. Editors that don't supply the beginning of the word can show the two letters instead.

If you see a suggestion with a gray ending, Space accepts the entire word. For example, `piuji` can show “perfe” with a gray “ct”. In editors that do not report the cursor position reliably, the suggestion panel shows the choice instead.

### Capital letters

For a name or sentence, hold Shift for the first key and keep typing normally. You can also tap Shift while a word is underlined to change its first letter’s case.

For initials, use Shift on each key. The printed letter comes first. Release Shift and tap Command on your typing side to switch to the mirror, then continue with the next letter or press Space. On the right, Shift + Y gives **Y**, and Command switches it to **T**. Option–Down works when the Command shortcut is off.

Turn on **Typing → Smart Caps** to capitalize a standalone “i”, including before an apostrophe in “I’m”. Keep typing to make a longer word such as “is”. Press Escape to keep your original keys. With the right hand, Shift–/ directly after a committed word favors **?** when the editor can confirm the preceding letter. If both choices appear, tap Right Command to choose **Z**. After a space, Shift–/ still starts a word with **Z**. Smart Caps starts off and works independently of learning.

At the beginning of a word or while spelling capitals, Shift with `;`, `,`, `.` or `/` gives **A**, **C**, **X** or **Z** on the right. Escape restores the original symbols. After an ordinary word these keys still type punctuation.

## Settings

**Typing** controls corrections, next words, panel visibility and shortcuts. Careful prioritizes exact matches, Balanced handles common mistakes, and Bold allows more repairs. **App rules** overrides these preferences for a chosen editor. Set corrections to Off to bypass the keyboard there.

**Dictionary** accepts personal words and sample phrases. Names keep their capitalization. A single word on a line sets a default. For words that share keys, put example phrases on separate lines. For example, `lets go` favors “lets” at the start, `okay lets` favors it after “okay”, and `two sets` favors “sets” after “two”. Both readings stay available. Remove the examples to restore the usual ranking. The input menu’s **Edit Personal Words** command opens the same file. See [how learning works](../MODEL.md) and [how to clear saved data](../PRIVACY.md).

**Typing → Suggestion panel** changes how often you see alternatives. Adaptive shows close calls such as “would” and “world”. Always shows the list whenever possible. On demand waits for a tap of Command on your typing side. Editing can still show choices. The setting leaves the Space default unchanged.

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
