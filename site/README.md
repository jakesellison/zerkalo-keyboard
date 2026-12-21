# Website

Edit `home.in`, `privacy.in`, `support.in` and the shared `document.in` template. From the repository root, run `make site` to regenerate the local pages and compressed Worker module. Run `make test-site` with [Playwright installed](../CONTRIBUTING.md#choose-a-test).

The build checks both “hello world” and “I would” with the same decoder and vocabulary the keyboard uses. The dictionary and native app stay out of the page. The guide needs no external scripts.

The `zerkalo-keyboard-home` Worker serves the homepage, /privacy and /support on zerkalo.ai and www.zerkalo.ai. Existing voice documents use `/privacy?product=voice` and `/support?product=voice`. Requests for other routes pass through to the prior service after static assets are checked. Retain the [versioned ZIP](../release/README.md#direct-preview) when updating the Worker.

## Traffic and downloads

Cloudflare already measures requests at the edge. Open the zerkalo.ai zone in **Analytics → HTTP Traffic**. The site includes no analytics SDK. The app sends no traffic events.

For a seven-day report, run `python3 tools/site-traffic.py` with `CLOUDFLARE_ZONE_ID` and a zone-scoped **Analytics Read** token in `CLOUDFLARE_ANALYTICS_TOKEN` from your secret manager. Alternatively, run [the same query](../tools/site-traffic.graphql) through an authenticated Cloudflare connector and pipe the GraphQL response to `python3 tools/site-traffic.py --stdin`. Keep reports outside the website. Confirmed installs cannot be measured this way.
