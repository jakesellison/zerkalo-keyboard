# Contributing to Zerkalo

Start with a small, reproducible change. Include the selected hand, a short invented key sequence, the expected output and the result you saw. For an editor-specific issue, include the editor and macOS versions. Use [private reporting](SECURITY.md) for security or privacy issues.

## Choose a test

Run commands from the repository root. The native app has no third-party package manager. Xcode supplies Swift, the macOS frameworks and the build tools.

| Command | What it does |
| --- | --- |
| `make check` | Runs portable decoder and replay tests with Node.js 22+ |
| `make app` | Builds an ad hoc signed practice and settings app in `build/Applications/` |
| `make keyboard` | Builds the input method in `build/Zerkalo.app`, runs composition checks and compiles two optional tools |
| `make test` | Builds both components and runs the portable, native editor, preferences, practice and icon tests |
| `make site` | Generates the website with Python 3 and Node.js |
| `make test-site` | Checks desktop and mobile layouts with Playwright and Chromium |

For native work, use Apple silicon, macOS 26+ and Xcode 26 with the macOS 26 SDK. Native UI tests open windows and require a logged-in desktop. They use synthetic input. The default build and tests never install an input source or publish a release.

For browser checks install Playwright locally with `npm install --no-save --package-lock=false playwright` and run `npx playwright install chromium`. You can instead set `CHROMIUM_EXECUTABLE_PATH` to an installed browser executable. Change the [site templates](site/) and regenerate. Generated files and screenshots are ignored.

## Optional evaluation

The default test suite runs on synthetic examples. These additional tools are for local experiments. Keep personal examples, exported reports and baselines out of issues and pull requests.

| Command | What it does |
| --- | --- |
| `./build-app.sh --baseline` then `./build-app.sh --regress` | Optional [private comparison](MODEL.md#checking-the-model) using local Guided tests. Keep the baseline outside commits. |
| `./build-app.sh --regress-sentences` | Compare historical versions of the retired sentence reviewer on the private baseline using the on-device model |
| `make test-messages` | Run the [private excerpt check](MODEL.md#private-message-excerpts) against the retired reviewer and clean controls |
| `./build-app.sh --regress-codex` | Check retained Codex learning choices separately, with assistance off |
| `./build-app.sh --test-omissions` | Checks the experimental missing-key suggestions on synthetic input for both hands |
| `./build-app.sh --omissions` | Compares missing-key suggestions on the frozen Guided suite and newer tests using earlier training data only |

## Test the input method

Prefer `./test-native.sh` for most changes. It drives a local text view without switching your keyboard. The practice app also works standalone. Both local builds share the installed product’s identifiers and data paths. Use a separate macOS account for installation testing.

On a **fresh test account**, build the input method, copy it to the user’s input methods folder and register it. The check below stops if a copy already exists.

```sh
make keyboard &&
  mkdir -p "$HOME/Library/Input Methods" &&
  test ! -e "$HOME/Library/Input Methods/Zerkalo.app" &&
  ditto build/Zerkalo.app "$HOME/Library/Input Methods/Zerkalo.app" &&
  build/setup register
```

Choose Zerkalo in System Settings → Keyboard → Text Input, then select it from the input menu. Keep your usual input source available. If it does not appear, save your work and log out and back in. See [removal steps](docs/typing.md#install-and-update).

The optional `build/probe` utility temporarily changes the active input source and sends synthetic keys to its test window. Run it only in an isolated session and keep the test window focused. Check your original source afterward. It is separate from the shipping app and the automated suite.

## Before opening a pull request

- Keep input processing local. Explain changes to data retention or file access in [PRIVACY.md](PRIVACY.md).
- Add a regression test for the behavior you changed. Check both hands and ordinary two-handed typing where applicable.
- Use synthetic samples. Keep reports, local preferences, signing materials and generated apps out of Git.
- Review `git diff --check` and include the commands you ran. Keep unrelated formatting changes separate.
- The project uses [GPLv3](LICENSE) for original code and separate [dictionary terms](NOTICE.md). Credit new data sources and explain how they were prepared.

Maintainers can find packaging steps in the [release guide](release/README.md). Signing and uploading are separate from local testing.
