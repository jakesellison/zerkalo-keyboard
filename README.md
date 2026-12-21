# Zerkalo

One-handed English typing on US QWERTY with either hand. Requires macOS 26 or later on Apple silicon. The [illustrated guide](https://zerkalo.ai) shows how mirrored keys work.

## Install and update

[Download the Mac preview](https://zerkalo.ai/#mac) or read the [setup guide](https://zerkalo.ai/support) and [privacy page](https://zerkalo.ai/privacy). The 0.26.0 preview is a Developer ID–signed ZIP containing the app and keyboard. It has no Apple notarization ticket. Gatekeeper rejected this build as “Unnotarized Developer ID” in testing. See [Apple’s guidance](https://support.apple.com/en-us/102445). Keep unsigned test packages private. See the [release guide](release/README.md) for signing and validation.

1. For an update, switch to your usual input source and quit Zerkalo with Command–Q.
2. For a single-app build, unzip the download and move **Zerkalo** into your Applications folder. For a signed and notarized package, follow Installer. Open **Zerkalo** in Applications.
3. Open **Zerkalo → Keyboard Setup** or click the status at the bottom of the window. Choose **Install Keyboard** or **Update Keyboard** if offered. If macOS still needs to discover it, click **Register Keyboard**. Follow the [keyboard steps](#try-the-keyboard-on-this-mac) below.
4. If the keyboard is missing or an old version is still running after an update, save your work and log out and back in. Keep your usual input source available.

To uninstall, select your usual keyboard. Remove Zerkalo in **System Settings → Keyboard → Text Input → Edit**. Quit Zerkalo. Use Finder’s **Go → Go to Folder** to locate `~/Applications` and `~/Library/Input Methods`. Move only the **Zerkalo.app** bundle in each folder to the Trash. Log out and back in. This leaves your personal dictionary, settings and any private test data in place.

## Lab

Zerkalo opens to **Practice**. Choose a collection and length, or switch to Free typing. **Results** opens after the final word of a guided test. **History** lets you save tests on this Mac and compare word accuracy, key accuracy and WPM over time. For details on replay, practice data and export, see the [Lab guide](Lab/README.md).

## Keyboard preferences

Open **Typing** under **Keyboard**. Set **Typing hand** to **Left** or **Right** (the default), then return to your editor. Command and Shift taps use the selected side. Use Command–K to find settings, exercises and results. The Z menu bar icon reopens the window. Closing or quitting Zerkalo leaves the input method running.

**Typing** controls automatic repairs, next words, panel visibility, and keyboard shortcuts. Careful keeps exact mirrored readings and requires a selection for repairs or completions. Balanced keeps the default confidence checks. Bold can accept a single dictionary repair on an unresolved sequence of at least six keys. Choose Off to bypass Zerkalo in editors. **App rules** overrides corrections and predictions per app. Use the app picker to add a terminal or editor. Settings are stored in `~/Library/Application Support/Zerkalo Keyboard/settings.json` and apply on editor activation. **Dictionary** edits personal vocabulary separately. Use **Dictionary → Learn corrections** to pause practice learning or **Forget all** to clear both hands.

## Try the keyboard on this Mac

1. Open **System Settings → Keyboard → Text Input → Edit**. Click **+**, search for **Zerkalo** under English, and add it. Review the macOS prompt. If it's already in the list, skip this step.
2. Choose **Zerkalo** once from the menu bar input menu. Keep your usual keyboard source available.
3. In a blank TextEdit document, type `hillo ooulk` with your right hand or `gessw wwrsd` with your left and press Space. Expect “hello world”. Then type a normal sentence with both hands.
4. These examples use the right-hand layout.
   - Type `piopl`. A gray “e” completes “people” with no panel. With a clear match, tap **right Command** once to reveal the choices without changing the word. Tap again to cycle. If a panel is already showing, the first tap cycles. The panel shows two choices for a close pair, or a full page for uncertain words and corrections. The original keys stay on the first page.
   - In right-hand mode, **Shift + ;** starts a capital A. Press Escape for a literal colon. A colon after a word still punctuates it.
   - While a word is underlined, tap **right Shift** to change the case of its first letter. Tap again to reverse it. For “Can”, type comma, semicolon, N, tap Shift, then press Space. On the left-hand layout, tap **left Shift**.
   - Within two seconds of accepting a word, tap **right Shift** alone to restore the literal keys with their trailing space. If you cycled after Space, it restores the previous choice. If you accepted a predicted next word, it removes that word. Using Shift in a shortcut or to type a capital cancels the tap.
   - Try `pun,u;yion.` for “punctuation.” or choose “typing” from `ypinh` and type a comma. Punctuation keeps a selected correction or completion without needing a space first. The keys `, . ; /` can still represent C, X, A and Z within words. Escape preserves literal keys.
   - Type `ooulk`. **Space** accepts “would” and adds a space. The previous choices disappear. Option–Down within two seconds opens them again while the same word is still at the cursor. A second **Space** within two seconds changes the word to “world” with one trailing space. Keep tapping Space while the panel is visible to cycle, or just start the next word. For a literal second space, wait a moment or use Shift–Space.
   - Type `piuji` for “perfe”. Look for a gray “ct” at the caret. The Graphite suggestion bar marks the selected word with a Space symbol and shows “perfectly” beside it. The expanded row separates your original keys with a thin divider. The gray letters stay outside your text until you accept them. Backspace deletes the last typed letter and clears the preview. The inline preview appears at the end of a document in editors that provide reliable caret coordinates. Elsewhere, use the usual suggestion bar. Space accepts “perfect”, and a second tap selects “perfectly”. Keep typing to finish the word yourself. After a deletion, Zerkalo waits for a short pause before offering alternatives, keeping the shorter text selected.
   - Type `puikijy` and press Space once for “predict”. The “As typed” option keeps the original keys. You can also click suggestions, use ↓ while the panel is visible or use Option–Down during composition. Tap **right Command** to cycle while typing. During the two-second review, use Space again to change the previous word. Right Command can also cycle a manually typed word when no next word is predicted. This works in apps that forward modifier taps. Command shortcuts still pass through.
   - After accepting a word, **Delete** removes the space and reopens the word. Delete again to shorten it. Each press removes one character, including the final letter in Chromium editors. Gray predictions are never counted as characters. Type more letters to update the suggestions. Press **Escape** during composition for literal keystrokes.
   - Type `jun,yion;liy` and press Space for “functionality”. The final Y key doubles as T, so the exact sequence ends in YY. For unknown strings of 7–24 keys, a single missing, extra, swapped or nearby key can be repaired when one word scores clearly above its alternatives. Press Space again to recover the original sequence, or Escape before committing. Try `pin;li.inh` to see the preview retain the beginning of “penalizing” through a nearby-key slip.
   - Try `,;n you ` for “can you ”. The gray **take** is a preview. Tap **right Command** to insert it with a space, then tap again for “a”, then “look”. When alternatives are visible, click the chevron to see more next words. Right Command can also accept the first suggestion in a next-word-only panel when the editor cannot display inline text. A panel of previous-word choices keeps its own cycling controls. You can also keep typing or press Escape to dismiss the suggestion. Space accepts the selected word. A left-side letter dismisses suggestions until Zerkalo recognizes mirrored input again. It detects keys, not hands.
5. To stop using Zerkalo, choose your regular input source. Remove the Zerkalo entry in Keyboard settings if desired.

| Keys you press | Other letters on those keys |
| --- | --- |
| Y U I O P | T R E W Q |
| H J K L ; | G F D S A |
| N M , . / | B V C X Z |

## Numbers and punctuation

Tap and release **Right Option (⌥)** by itself to see the key map. In left-hand mode, use **Left Option**. You can also click a symbol in the map. In **Practice → Free typing**, click **123** to try it. You can disable the Option shortcut in **Typing → Shortcuts**.

| Right hand | Left hand | Output |
| --- | --- | --- |
| `Y U I O P` | `Q W E R T` | `1 2 3 4 5` |
| `H J K L ;` | `A S D F G` | `6 7 8 9 0` |
| `N M , . /` | `Z X C V B` | `! ' , . ?` |

- Tap **Shift** on the same side to cycle through two more pages of symbols and back to digits. Press a mark to insert it and return to letters.
- Digits keep the pad open. Periods, commas, colons, slashes and hyphens between digits return you to the digits page. **Space** adds a space and closes the pad. **Option** or **Esc** closes it without inserting anything.
- With your right hand, tap Option and type `yu.i` for **12.3**. Type `hillo`, tap Option and press `n` for **hello!**. For **doesn't**, type `koiln`, tap Option, then type `my` and press Space.

## Personal words and privacy

Choose **Edit Personal Words…** in the input menu to open the Fold practice file at `~/Library/Application Support/FoldPractice/writing.txt` in your default text editor. Zerkalo creates an empty file on the first request if needed. Add a name on its own line, such as `Zerkalo`, or write sample sentences to bias suggestions. Save as plain text and return to your original editor to refresh the list. Explicit entries preserve their capitalization and take priority over predictions. The Mac decoder reads up to 20,000 characters. It uses a bundled word list and short phrase matches. It keeps up to 12 consecutive entries in memory while you edit, clearing them on a change of input session. Typing stays on this Mac. Zerkalo only creates the personal file on request and never appends typing to it.

The keyboard passes through key events when the system reports secure input. Use your usual keyboard source for passwords, terminal work, and apps that handle text composition differently. Double-Space and Delete rely on the editor reporting the exact committed text and cursor position. If those checks fail, Zerkalo leaves the previous text untouched and passes through the keystroke. Moving the cursor, switching fields or typing literal text can end the edit history. Some ambiguous words, punctuation and names may need manual correction.

## Practice learning

Zerkalo learns in **Practice**. Guided exercises provide the intended words. In **Free typing**, choose a correction, fix a mistyped key with Backspace or open **Review word → Set target** to say what you meant. The counter shows how many corrections in this run supplied a usable example. There is no save step.

The app keeps a separate profile for each hand. With **History → Save completed tests** enabled, it rebuilds patterns from up to 40 eligible guided tests. When History is off, completed guided tests can still add counts for letter slips and repeated keys. Free typing contributes only counts to the existing settings. Its raw text and edits stay in the active session unless you expressly export from Results.

The keyboard reads the profile when you focus an editor. It uses recent text to suggest words and handle edits. Training happens only in the app. Balanced and Bold can apply learned corrections. Careful and Off bypass them. **Dictionary → Learn corrections** controls both learning and use of patterns. **Forget all** clears the patterns for both hands and excludes older tests from future training. Personal words and saved History remain intact.

See [How Zerkalo learns](MODEL.md) for thresholds, the data flow and the local evaluation command.

## Context and prediction

In one-handed Balanced and Bold modes, a rare exact reading can have a much more common neighbor. For example, after “the light”, `mo,i` suggests **move** before **voce** because comma sits next to M. The exact reading stays selectable. This automatic repair requires an internal punctuation key, an adjacent key on the same row and a large frequency gap over both the original and the next closest word. Saved readings and matching phrases take precedence. Careful keeps the exact reading.

The Mac keyboard uses up to 120 characters of recent words composed through Zerkalo. Up to five preceding words help rank competing readings. Longer phrase matches have priority, with personal examples breaking ties. A matching completion can preserve the readable prefix while the keys are ambiguous. Saved phrases and common expressions supply immediate continuations. On a Mac where Apple’s on-device language model is available, a background task requests six short continuations after at least two words in one-handed use. The keyboard tracks up to six possible continuations. Committing punctuation starts a fresh context for the next phrase. Space closes the current word’s panel, including manually revealed options. During the two-second correction window you can bring back the row with Option–Down or change the previous word directly with a second Space. The chevron reveals up to three next words. The Next row appears automatically when the inline preview cannot be placed. The first suggestion stays in gray at the end of the document for up to 12 seconds in compatible editors. Late results can add alternatives but cannot change a selection. Switching editors, using left-side letters, or deleting cancels pending predictions. The browser demo uses dictionary and phrase matching only.

## Build and verify

From this directory on a Mac with Xcode 26, run the following commands. For a single installer, see [Packaging](release/README.md).

```sh
./build.sh
./test-native.sh
./build-lab.sh
./build-lab.sh --test-app
./build-lab.sh --test
swift -module-cache-path build/cache tests/Icons.swift
build/setup status
```

The first command builds the input source and runs the decoder tests. The second tests the session with a local NSTextView client. The remaining builds create Zerkalo and run both the settings and practice checks against the same app sources. The icon check verifies the supplied Keycap V3 app icon and both scales of the 18-point template in the input menu. These tests do not establish that macOS has enabled the keyboard. For a new local install, use the following commands with Zerkalo inactive.

```sh
ditto build/Zerkalo.app "$HOME/Library/Input Methods/Zerkalo.app"
ditto build/Applications/Zerkalo.app "$HOME/Applications/Zerkalo.app"
build/setup register
```

After enabling the keyboard in System Settings, run `build/probe` to try the sample in a temporary editor. The probe selects Zerkalo, sends key codes to its own window, checks the panel visibility and committed text, then attempts to restore the previous input source. Run `build/probe --adaptive` to check quiet completions, manual reveal and undo. Run `build/probe --inline` to check placement, deletion, and continued typing. Run `build/probe --chain` to check three successive next-word acceptances. Run `build/probe --predictions` on an Apple Intelligence enabled Mac to check the next-word preview and left-side dismissal. Test your preferred apps separately.

## Website

Run `python3 site/make.py` and `node site/worker.mjs` to generate the standalone page and Cloudflare Worker. With Playwright and its Chromium browser installed, run `node tests/webtest.cjs`. To test production, pass `https://zerkalo.ai/` as the final argument.

The Worker `zerkalo-keyboard-home` serves the homepage, /privacy and /support on zerkalo.ai and www.zerkalo.ai. The original voice documents remain available through `/privacy?product=voice` and `/support?product=voice`. Other paths pass through to the existing custom domain service `zerkalo-site` after Cloudflare checks static assets. Preserve the release ZIP as a Worker static asset when deploying website changes. See the [release notes](release/README.md#direct-preview). Both wildcard routes belong to the keyboard Worker. Removing just those two routes would return the homepage to the existing service. The Red Ducks listing lives separately in the redducks-site Git repository.

The guide computes its example words with the keyboard decoder at build time. The dictionary is CC BY-SA 4.0. See [word list credits](build/Credits.txt).
