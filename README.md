# Zerkalo

**One-handed typing for Mac.** Use the left or right half of a US QWERTY keyboard to type English. Zerkalo runs offline on Apple silicon with macOS 26 or later.

[Download the Mac beta](https://zerkalo.ai/#mac) · [See how it works](https://zerkalo.ai/#how) · [Setup](https://zerkalo.ai/support) · [Privacy](PRIVACY.md)

## Type your first word

Each key can stand for two letters. With your right hand, press **H I L L O** and then **Space**. The I key can also mean E, so Zerkalo can read the word as **hello**.

| What you want | Right hand | Left hand |
| --- | --- | --- |
| hello | `hillo` | `gessw` |
| hello world | `hillo ooulk` | `gessw wwrsd` |
| I would | `i ooulk` | `e wwrsd` |

The same five keys can spell **world** or **would**. Zerkalo uses the words before them to rank the choices. Tap **Command** on your typing side to cycle through suggestions. **Space** accepts the highlighted word. **Esc** keeps the original keys.

<img src="docs/welcome.png" width="384" alt="The right-hand practice guide highlights H, the first key in H I L L O.">

## Try it on your Mac

1. [Download Zerkalo 0.28.25](https://zerkalo.ai/downloads/Zerkalo-0.28.25-arm64-notarized.zip), unzip it and move the app to Applications. Red Ducks Studio signed the app and keyboard. Apple notarized both.
2. Open **Practice → Free typing** to try the examples. You can do this before installing the system keyboard.
3. To type in other apps, choose **Zerkalo → Keyboard Setup**. Follow the [setup guide](https://zerkalo.ai/support#install) to enable the input source. Keep your usual keyboard available for passwords and terminal commands.

[Shortcuts and editing](docs/typing.md) · [Practice and results](app/README.md) · [Verify the release](release/README.md#direct-preview) · [Source for 0.28.25](https://github.com/jakesellison/zerkalo-keyboard/tree/v0.28.25)

## What gets saved?

The keyboard ranks suggestions on your Mac. It keeps recent context in memory while you edit. Red Ducks Studio receives no keystrokes, dictionary entries or practice history.

- **Dictionary** saves words and example phrases you choose to add.
- **Learn for 24h** records suggestion activity, timing and counts of common word choices for the selected app. Choices can include the preceding word.
- **Practice** can save learning patterns and detailed Guided test reports. Free typing has a separate **Record keys** control that can capture text you erase.

[Trace a word through the code, inspect local files and delete saved data](PRIVACY.md).

## Build from source

Clone this repository and enter the project directory.

```sh
git clone https://github.com/jakesellison/zerkalo-keyboard.git
cd zerkalo-keyboard
```

On an Apple silicon Mac with Xcode 26 and the macOS 26 SDK, build and open the standalone practice app.

```sh
make app
open build/Applications/Zerkalo.app
```

The local app uses the same settings and data paths as the distributed app. Building it leaves your active input source alone. See [testing the input method](CONTRIBUTING.md#test-the-input-method) for the separate keyboard build.

| Command | Requirements | Checks |
| --- | --- | --- |
| `make check` | Node.js 22+ and Make | Decoder and replay tests, no Mac required |
| `make test` | Node.js 22+, Xcode 26 and a logged-in Mac | Both builds, portable tests, native editing, settings, practice and icons |
| `make test-site` | Python 3, Node.js, Playwright and Chromium | Interactive guide and download pages at four viewport sizes |

## Where to look

| Question | Start here |
| --- | --- |
| How does a key become a word? | [Input events](keyboard/main.swift), [composition](engine/Core.swift), [decoder](engine/engine.js) |
| How are suggestions ranked? | [Model guide](MODEL.md), [public training data and reproduction steps](tools/context/README.md) |
| How does personalization work? | [Practice learning](app/PracticeLearning.swift), [word choices](engine/WordChoices.swift), [app feedback](keyboard/Feedback.swift) |
| How do I make a change? | [Contributing](CONTRIBUTING.md), [tests](tests/), [website](site/) |

For security or privacy concerns, [report the issue privately](SECURITY.md). Please use invented examples in public issues.

## License

Zerkalo’s original code is licensed under [GPLv3](LICENSE) (`GPL-3.0-only`). The English word list is adapted from wordfreq and remains under CC BY-SA 4.0. See [attribution](NOTICE.md) and [dictionary credits](engine/Credits.txt).
