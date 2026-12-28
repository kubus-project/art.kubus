import assert from 'node:assert/strict';

// Hold the bootstrap request until both phone sizes have shown the slow path.
export async function checkSlowStart(page, url, screenshotPrefix) {
  let release;
  const gate = new Promise(resolve => { release = resolve; });
  await page.route('**/flutter_bootstrap.js*', async route => {
    await gate;
    await route.fallback();
  });
  try {
    await page.setViewportSize({ width: 320, height: 400 });
    await page.goto(url, { waitUntil: 'domcontentloaded' });
    await page.locator('#kubus-start.waiting').waitFor({ timeout: 20000 });
    // Not document.fonts.ready: WebKit settles that promise only after the load
    // event, which the held bootstrap keeps away, so it would wait for ever.
    // The pictures below skip Playwright's own wait on it for the same reason.
    await page.waitForFunction(() => document.fonts.status === 'loaded', undefined, { timeout: 20000 });
    process.env.PW_TEST_SCREENSHOT_NO_FONTS_READY = '1';
    for (const [width, height] of [[320, 400], [390, 844]]) {
      await page.setViewportSize({ width, height });
      await page.screenshot({ path: `${screenshotPrefix}-${height}.png` });
      const state = await page.evaluate(() => {
        const panel = document.querySelector('#kubus-start');
        const style = getComputedStyle(panel);
        const line = panel.getBoundingClientRect();
        const links = [...document.querySelectorAll('#kubus-home-links a')];
        return {
          passThrough: style.pointerEvents === 'none' && style.backgroundColor === 'rgba(0, 0, 0, 0)',
          visible: line.top >= 0 && line.bottom <= innerHeight && line.height > 0,
          retry: !!document.querySelector('#kubus-start-retry').getClientRects().length,
          reachable: links.length > 0 && links.every(link => {
            const box = link.getBoundingClientRect();
            return box.top >= line.bottom &&
              link.contains(document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2));
          }),
        };
      });
      assert.deepEqual(state, { passThrough: true, visible: true, retry: false, reachable: true },
        `Slow start at ${width}x${height}`);
    }
  } finally {
    delete process.env.PW_TEST_SCREENSHOT_NO_FONTS_READY;
    release();
  }
}
