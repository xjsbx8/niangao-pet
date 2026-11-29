import { chromium } from 'playwright';

const PORT = process.env.PET_CDP_PORT || '9334';
const browser = await chromium.connectOverCDP(`http://127.0.0.1:${PORT}`);

async function dashboardPage() {
  for (let i = 0; i < 40; i += 1) {
    const ctx = browser.contexts()[0];
    const page = ctx.pages().find((p) => p.url().includes('dashboard_window'));
    if (page) return page;
    await new Promise((r) => setTimeout(r, 500));
  }
  throw new Error('dashboard page not found');
}

const results = [];

for (const mode of ['story', 'endless', 'rush']) {
  const page = await dashboardPage();
  await page.evaluate(async () => {
    await window.petAPI?.showDashboard?.();
  });
  await page.waitForSelector(`[data-game-mode="${mode}"]`, { state: 'visible', timeout: 30000 });
  await page.click(`[data-game-mode="${mode}"]`);

  await page.waitForFunction(
    () => {
      const view = document.getElementById('game-view');
      const canvas = view?.querySelector('canvas');
      if (!view || !canvas) return false;
      return view.getBoundingClientRect().width > 0 && canvas.width > 0 && canvas.height > 0;
    },
    null,
    { timeout: 90000 },
  );
  await page.waitForTimeout(2500);

  const info = await page.evaluate(() => {
    const view = document.getElementById('game-view');
    const canvas = view?.querySelector('canvas');
    const gl = canvas?.getContext('webgl2') || canvas?.getContext('webgl');
    const rect = view?.getBoundingClientRect();
    return {
      view: rect ? [Math.round(rect.width), Math.round(rect.height)] : null,
      canvas: canvas ? [canvas.width, canvas.height] : null,
      glOk: !!gl && !gl.isContextLost(),
      renderer: gl ? gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info')?.UNMASKED_RENDERER_WEBGL ?? gl.RENDERER) : null,
      text: (view?.innerText || '').replace(/\s+/g, ' ').slice(0, 160),
    };
  });
  await page.screenshot({ path: `qa/win-${mode}.png` });
  results.push({ mode, ...info });

  await page.evaluate(() => document.getElementById('exit-game-btn')?.click());
  await page.waitForTimeout(3000);
  for (let i = 0; i < 60; i += 1) {
    const ready = await page.evaluate(() => !!document.querySelector('[data-game-mode="story"]'));
    if (ready) break;
    await page.waitForTimeout(500);
  }
}

console.log(JSON.stringify(results, null, 2));
await browser.close();
