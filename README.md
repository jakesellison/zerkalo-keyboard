# Zerkalo

Type English with either hand on a Mac. Each key can stand for its own letter or its mirror on the other side of a US QWERTY keyboard.

Try `hillo` with your right hand or `gessw` with your left, then press Space. Both spell **hello**. Context helps when the same keys can spell more than one word.

| Right-hand keys | After “hello” | After “I” |
| --- | --- | --- |
| `ooulk` | hello **world** | I **would** |

[See the interactive guide](https://zerkalo.ai/) · [Keyboard shortcuts](docs/typing.md) · [How predictions work](MODEL.md)

## Try it on a Mac

Zerkalo requires **Apple silicon and macOS 26 or later**. The [0.26.0 preview](https://zerkalo.ai/#mac) is signed with Developer ID. It has no Apple notarization ticket. Gatekeeper blocked it in our test. See [setup and compatibility](https://zerkalo.ai/support) and [release verification](release/README.md#direct-preview).

To try the app from source, install Xcode 26 with the macOS 26 SDK. Run these commands from the repository root.

```sh
make app
open build/Applications/Zerkalo.app
```

On a fresh setup, choose a hand and follow the highlighted keys to type “hello”. Skip anytime or replay from **Zerkalo → Welcome to Zerkalo**. This walkthrough is in the development build. The downloadable 0.26.0 preview opens with keyboard setup.

Choose **Practice → Free typing** and click the typing area. You can try the decoder here without installing an input source. Select your hand in **Typing**. Tap Command on that side to cycle suggestions, Shift to capitalize, or Option for numbers and punctuation.

The app and keyboard are separate executables. To use Zerkalo across apps, follow the [local keyboard build instructions](CONTRIBUTING.md#test-the-input-method) or use Keyboard Setup in the distributed preview.

<img src="docs/welcome.png" width="384" alt="First launch in the development build. The right-hand guide highlights H in H I L L O, followed by Space.">

## What happens to your typing?

Suggestions run on your Mac. The keyboard keeps recent words in memory while you edit. We don’t receive your keystrokes, dictionary or practice history.

Learning happens in Practice. If you enable **History → Save completed tests**, Zerkalo stores guided test keystrokes and timings on your Mac. Free typing is excluded from automatic reports. [Inspect the data paths and deletion controls](PRIVACY.md).

## Explore the code

| Directory | Start here |
| --- | --- |
| [engine](engine/) | [Ranking and spelling](engine/engine.js), [Swift composition and on-device prediction](engine/Core.swift), [settings](engine/Settings.swift) |
| [keyboard](keyboard/) | [InputMethodKit events](keyboard/main.swift), editing and suggestion windows |
| [app](app/) | [Practice](app/Session.swift), [learning](app/PracticeLearning.swift), preferences and keyboard setup |
| [tests](tests/) | Decoder, native editor, practice, installation and website checks |
| [tools](tools/) | Optional evaluation and input-source utilities |
| [site](site/) | The guide, privacy page and support site |

Run `make check` with Node.js 22 or later to test the decoder and replay logic on any platform. Run `make test` for the full native suite on a logged-in Mac. See [Contributing](CONTRIBUTING.md) and [reporting a security issue](SECURITY.md).

## License

Zerkalo’s original code is [GPLv3](LICENSE) (`GPL-3.0-only`). The English word list is adapted from wordfreq and remains under CC BY-SA 4.0. See the [attribution notice](NOTICE.md) and [dictionary credits](engine/Credits.txt).
