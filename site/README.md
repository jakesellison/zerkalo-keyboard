# Website

Edit `home.in`, `privacy.in`, `support.in` and the shared `document.in` template. From the repository root, run `make site` to regenerate the local pages and compressed Worker module. Run `make test-site` with [Playwright installed](../CONTRIBUTING.md#choose-a-test).

The build checks both “hello world” and “I would” with the same decoder and vocabulary the keyboard uses. The dictionary and native app stay out of the page. The guide needs no external scripts.

The `zerkalo-keyboard-home` Worker serves the homepage, /privacy and /support on zerkalo.ai and www.zerkalo.ai. Existing voice documents use `/privacy?product=voice` and `/support?product=voice`. Requests for other routes pass through to the prior service after static assets are checked. Retain the [versioned ZIP](../release/README.md#direct-preview) when updating the Worker.
