// A Flutter host is inserted before the engine paints. Observe the actual event
// from navigation onward, then require a visible, unobstructed rendering surface.
export async function observeFirstFrame(page) {
  await page.addInitScript(() => {
    window.addEventListener('flutter-first-frame', () => { window.__qaFirstFrame = true; }, { once: true });
  });
}

export async function waitForUsableFrame(page) {
  const deadline = Date.now() + 90000;
  await page.waitForFunction(() => {
    if (!window.__qaFirstFrame || !document.documentElement.hasAttribute('data-kubus-drawn') ||
        document.querySelector('#splash, #splash-branding, #kubus-home-links, #kubus-start')) return false;
    const view = document.querySelector('flutter-view');
    if (!view || view.inert || getComputedStyle(view).visibility !== 'visible' || getComputedStyle(view).opacity === '0') return false;
    const rect = view.getBoundingClientRect();
    const hit = document.elementFromPoint(innerWidth / 2, innerHeight / 2);
    return rect.width > 0 && rect.height > 0 && view.contains(hit);
  }, undefined, { timeout: 90000 });
  const surface = page.locator('flutter-view canvas:visible').first();
  await surface.waitFor({ state: 'visible', timeout: Math.max(1, deadline - Date.now()) });
  for (;;) {
    try {
      return await expectPaintedSurface(page, surface, deadline);
    } catch (error) {
      const left = deadline - Date.now();
      if (!(error instanceof UnpaintedSurface) || left <= 250) throw error;
      await page.waitForTimeout(250);
    }
  }
}

class UnpaintedSurface extends Error {}

// Playwright visibility and hit testing both accept opacity zero. Follow
// Flutter's shadow hosts, then sample the composited pixels (also for WebGL).
export async function expectPaintedSurface(page, surface, deadline = Date.now() + 10000) {
  const remaining = () => Math.max(1, deadline - Date.now());
  const opaque = await surface.evaluate(canvas => {
    let opacity = 1;
    for (let node = canvas; node; node = node.parentElement || node.getRootNode().host) {
      const style = getComputedStyle(node);
      if (style.visibility !== 'visible' || node.inert) return false;
      opacity *= Number(style.opacity);
    }
    return opacity >= 0.01;
  }, undefined, { timeout: remaining() });
  if (!opaque) throw new UnpaintedSurface('Flutter surface is transparent');
  const png = await surface.screenshot({ scale: 'css', timeout: remaining() });
  const painted = await page.evaluate(async data => {
    const image = new Image();
    image.src = 'data:image/png;base64,' + data;
    await image.decode();
    const sample = document.createElement('canvas');
    sample.width = sample.height = 128;
    const ctx = sample.getContext('2d');
    ctx.drawImage(image, 0, 0, 128, 128);
    const pixels = ctx.getImageData(0, 0, 128, 128).data;
    const counts = new Map();
    let dominant = 0;
    for (let i = 0; i < pixels.length; i += 4) {
      const color = (pixels[i] << 16) | (pixels[i + 1] << 8) | pixels[i + 2];
      const count = (counts.get(color) || 0) + 1;
      counts.set(color, count);
      if (count > (counts.get(dominant) || 0)) dominant = color;
    }
    const rgb = [dominant >> 16, (dominant >> 8) & 255, dominant & 255];
    let contrasting = 0;
    for (let i = 0; i < pixels.length; i += 4) {
      if (rgb.some((channel, j) => Math.abs(pixels[i + j] - channel) > 12)) contrasting++;
    }
    return contrasting * 100 >= pixels.length / 4;
  }, png.toString('base64'));
  if (!painted) throw new UnpaintedSurface('Flutter surface has no visible content');
}
