const { chromium } = require('playwright'),
  assert = require('node:assert/strict'),
  { createServer } = require('node:http'),
  { readFileSync } = require('node:fs');
(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_EXECUTABLE_PATH });
  const archive = '/downloads/Zerkalo-0.28.25-arm64-notarized.zip';
  // Native downloads may bypass browser request interception. Serve an isolated
  // fixture locally and check the live URLs without generating download traffic.
  const server = createServer((req, res) => {
    if (req.url === archive) {
      res.writeHead(200, { 'Content-Type': 'application/zip' });
      return res.end('download fixture');
    }
    const page = new Map([['/', 'index'], ['/privacy', 'privacy'], ['/support', 'support']]).get(req.url);
    if (!page) return res.writeHead(404).end();
    res.writeHead(200, { 'Content-Type': 'text/html' });
    res.end(readFileSync('site/' + page + '.html'));
  });
  try {
    const live = process.argv[2];
    if (!live) await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    const url = live || 'http://127.0.0.1:' + server.address().port + '/';
    const errors = [];
    for (const [width, height] of [
      [1440, 900],
      [390, 844],
      [320, 568],
      [812, 375],
    ]) {
      const mobile = width < 500;
      const tab = await browser.newPage({ viewport: { width, height }, hasTouch: mobile, isMobile: mobile });
      tab.on('pageerror', (e) => errors.push(e.message));
      tab.setDefaultTimeout(4500);
      await tab.goto(url);
      const click = (selector) => (mobile ? tab.tap(selector) : tab.click(selector));
      assert.equal(
        await tab.locator('#try,#play,#board,#field,[data-demo],a[href$=".pkg"],a[href$=".dmg"]').count(),
        0,
      );
      assert.doesNotMatch(
        await tab.locator('body').innerText(),
        /\bLab\b|try typing|play demo|browser demo/i,
      );
      assert.equal(await tab.textContent('#strokes'), 'hilloooulk');
      assert.equal(await tab.textContent('#reading'), 'helloworld');
      assert.deepEqual(
        await tab
          .locator('#strokes [data-mirror]')
          .evaluateAll((nodes) => nodes.map((n) => n.dataset.mirror)),
        [...'gesswwwrsd'],
      );
      const timing = await tab.evaluate(() =>
        ['#strokes [data-mirror]', '#threads use', '#reading .arrival'].map((s) =>
          Array.from(document.querySelectorAll(s), (n) => getComputedStyle(n).animationDelay),
        ),
      );
      assert.equal(new Set(timing[0]).size, 10);
      assert.deepEqual(timing[0], timing[1]);
      assert.deepEqual(timing[0], timing[2]);
      if (!mobile) {
        await tab.locator('#strokes span').nth(1).hover();
        assert.equal(await tab.textContent('#reading .lit'), 'e');
        assert.equal(await tab.locator('#threads g.lit').count(), 1);
        await tab.mouse.move(0, 0);
      }
      await click('#weave');
      assert.equal(await tab.getAttribute('#weave', 'aria-pressed'), 'true');
      await click('#weave');
      const repo = 'https://github.com/jakesellison/zerkalo-keyboard';
      const source = tab.getByRole('link', { name: 'Open source on GitHub' });
      assert.ok(await source.isVisible());
      assert.equal(await source.getAttribute('href'), repo);
      if (mobile) assert.ok(await source.evaluate((link) => link.getBoundingClientRect().bottom <= innerHeight));
      assert.equal(await tab.getAttribute('.download-links a:nth-child(2)', 'href'), repo + '/tree/v0.28.25');
      assert.ok(await tab.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      await tab.screenshot({ path: 'build/home-' + width + '.png' });
      const checkDownload = async (selector) => {
        const link = tab.locator(selector);
        assert.equal(await link.getAttribute('href'), archive);
        assert.equal(await link.getAttribute('download'), 'Zerkalo-0.28.25.zip');
        await link.scrollIntoViewIfNeeded();
        if (live) return;
        const position = await tab.evaluate(() => [location.href, scrollY]);
        const [download] = await Promise.all([tab.waitForEvent('download'), click(selector)]);
        assert.equal(download.suggestedFilename(), 'Zerkalo-0.28.25.zip');
        assert.equal(await download.failure(), null);
        assert.deepEqual(await tab.evaluate(() => [location.href, scrollY]), position);
      };
      assert.match(await tab.innerText('.file-note'), /3 MB ZIP · Notarized by Apple/);
      await checkDownload('nav .navlink');
      await checkDownload('#store');
      await checkDownload('#mac a[download]');
      assert.match(await tab.innerText('#store'), /Download for Mac/);
      assert.equal(await tab.getAttribute('#mac a[download]', 'aria-describedby'), 'requirements');
      assert.match(await tab.innerText('#requirements'), /Apple silicon · macOS 26 or later/);
      assert.equal((await tab.innerText('#mac .primary')).trim(), 'Download for Mac');
      assert.doesNotMatch(await tab.innerText('#mac'), /ZIP|notarized|0\.26|SHA-256|Preview/);
      assert.equal(await tab.getAttribute('.download-links a:first-child', 'href'), '/support#install');
      assert.equal(await tab.getAttribute('.download-links a:last-child', 'href'), '/privacy');
      assert.equal(await tab.locator('a[download]').count(), 3);
      assert.doesNotMatch(await tab.innerText('body'), /Coming soon|Request an invite|Mac App Store/i);
      await tab.screenshot({ path: 'build/download-' + width + '.png' });
      await click('#about');
      assert.ok(await tab.isVisible('#notice'));
      assert.match(await tab.innerText('#notice'), /Primer Octicons/);
      await click('#notice button');
      await click('#faq summary');
      assert.ok(await tab.isVisible('#faq details p'));
      assert.equal(await tab.getAttribute('#faq a[href="/privacy"]', 'href'), '/privacy');
      assert.equal(await tab.locator('#layout>div').count(), 5);
      assert.equal(await tab.locator('.diagram svg').count(), 0);
      assert.equal(
        await tab
          .locator('#layout>div')
          .nth(1)
          .locator('span')
          .evaluateAll((keys) =>
            keys
              .slice(1, 11)
              .map((k) => k.textContent)
              .join(''),
          ),
        'qwertyuiop',
      );
      assert.equal(
        await tab
          .locator('#layout span')
          .evaluateAll((keys) => keys.filter((k) => /^[a-z]$/.test(k.textContent)).length),
        26,
      );
      const scroll = async (p) => {
        await tab.evaluate((p) => {
          const section = document.querySelector('#how'),
            stage = document.querySelector('.story');
          window.scrollTo(
            0,
            scrollY + section.getBoundingClientRect().top + (section.offsetHeight - stage.offsetHeight) * p,
          );
        }, p);
        await tab.waitForTimeout(540);
        assert.ok(await tab.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      };
      const letters = () =>
        tab.locator('#tracks>div span').evaluateAll((nodes) =>
          nodes
            .filter((n) => +getComputedStyle(n).opacity > 0.99)
            .map((n) => n.textContent)
            .join(''),
        );
      assert.equal(await tab.locator('.marks,.story-nav,[data-move]').count(), 0);
      const faq = await tab
        .locator('details')
        .filter({ hasText: 'How do I accept the next word?' })
        .textContent();
      assert.doesNotMatch(faq, /,;n|can you/i);
      assert.match(faq, /Command/);
      await scroll(0);
      assert.equal(await tab.getAttribute('#progress', 'aria-valuenow'), '0');
      assert.equal(await letters(), '');
      await scroll(0.185);
      assert.equal(await letters(), 'ow');
      await scroll(0.565);
      assert.equal(await letters(), 'owowurlskd');
      const rows = () =>
        tab.locator('#tracks .picked').evaluateAll((nodes) =>
          nodes.map((n) => {
            const r = n.getBoundingClientRect(),
              t = n.closest('#tracks').getBoundingClientRect();
            return Math.round(r.y + r.height / 2 - t.y - t.height / 2) || 0;
          }),
        );
      const meter = await tab
        .locator('#progress')
        .evaluate((el) => [
          el.getBoundingClientRect().top,
          el.clientHeight,
          new DOMMatrix(getComputedStyle(el, '::before').transform).a,
        ]);
      assert.equal(meter[0], 0);
      assert.equal(meter[1], 3);
      assert.ok(
        await tab.locator('#progress').evaluate((el) => {
          const box = el.getBoundingClientRect();
          return Math.abs(box.left) < 0.1 && Math.abs(box.right - document.documentElement.clientWidth) < 0.1;
        }),
      );
      assert.ok(Math.abs(meter[2] - 0.565) < 0.002);
      const start = await rows();
      assert.deepEqual(start.map(Math.sign), [1, -1, 1, -1, 1]);
      await scroll(0.699);
      const moving = await rows();
      assert.equal(moving[0], 0);
      assert.ok(moving[1] > start[1] && moving[1] < 0);
      assert.deepEqual(moving.slice(2), start.slice(2));
      await scroll(0.99);
      assert.deepEqual(await rows(), [0, 0, 0, 0, 0]);
      assert.equal(await letters(), 'world');
      assert.equal(await tab.textContent('#match'), 'hello world');
      await click('[data-context="I"]');
      await tab.waitForTimeout(420);
      assert.equal(await letters(), 'would');
      assert.equal(await tab.textContent('#match'), 'I would');
      await scroll(0.565);
      assert.equal(await letters(), 'owowurlskd');
      await tab.emulateMedia({ reducedMotion: 'reduce' });
      await scroll(0.2);
      await tab.waitForFunction(() => document.querySelector('.story').dataset.step === '1');
      assert.equal(await letters(), 'owow');
      await scroll(0.46);
      await tab.waitForFunction(() => document.querySelector('.story').dataset.step === '2');
      await scroll(0.86);
      await tab.waitForFunction(() => document.querySelector('.story').dataset.step === '3');
      assert.equal(await letters(), 'would');
      assert.equal(
        await tab.evaluate(() => document.querySelector('#weave').getAnimations({ subtree: true }).length),
        0,
      );
      await scroll(1);
      assert.equal(await tab.getAttribute('#progress', 'aria-valuenow'), '100');
      await tab.evaluate(() => scrollTo(0, 0));
      await tab.waitForFunction(() => document.querySelector('#progress').clientHeight === 1);
      assert.ok(
        await tab
          .locator('#progress')
          .evaluate(
            (el) =>
              el.clientWidth === el.closest('.wrap').clientWidth &&
              el.clientWidth < document.documentElement.clientWidth,
          ),
      );
      for (const name of ['privacy', 'support']) {
        const target = new URL('/' + name, url).href;
        await tab.goto(target);
        assert.ok(await tab.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        assert.equal(await tab.getAttribute('aside a', 'href'), '/' + name + '?product=voice');
        await checkDownload('nav .navlink');
        const body = await tab.innerText('main');
        if (name === 'privacy') {
          assert.match(body, /doesn’t receive your keystrokes/);
          assert.match(body, /Learn for 24h/);
          assert.match(body, /30 days/);
          assert.match(body, /Record keys/);
          assert.match(body, /including text you erase/);
          assert.doesNotMatch(body, /learns only in Practice/);
          assert.match(body, /individual practice keystrokes/);
          assert.match(body, /Open folder/);
          assert.match(body, /Cloudflare/);
        } else {
          assert.match(body, /Keyboard Setup/);
          assert.match(body, /Add a name/);
          assert.match(body, /Update keyboard/);
          assert.ok(await tab.isVisible('#install'));
          await checkDownload('main a[download]');
          await click('.checksum summary');
          assert.match(await tab.innerText('.checksum'), /Apple notarized both/);
          assert.equal(await tab.innerText('.checksum code:last-child'), 'f7e2849b8984a005dffbcc9db8b080f50ee97cef31c82cf152f81d7b45ec34c7');
          assert.ok(await tab.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
          await click('.checksum summary');
        }
        await tab.screenshot({ path: 'build/' + name + '-' + width + '.png' });
      }
      await tab.close();
      console.log('Passed at', width, height);
    }
    assert.deepEqual(errors, []);
  } finally {
    if (server.listening) server.close();
    await browser.close();
  }
})();
