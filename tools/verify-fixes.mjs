import { chromium } from 'playwright';

const browser = await chromium.connectOverCDP(`http://127.0.0.1:${process.env.PET_CDP_PORT || '9336'}`);
const ctx = browser.contexts()[0];
const page = ctx.pages().find((p) => p.url().includes('dashboard_window'));
if (!page) throw new Error('dashboard page missing');

const out = { settings: {}, modes: [] };

await page.evaluate(() => window.petAPI?.showDashboard?.());
await page.waitForTimeout(1200);

out.settings = await page.evaluate(async () => {
  const scroll = document.querySelector('.content-scroll');
  const before = {
    clientH: scroll.clientHeight,
    scrollH: scroll.scrollHeight,
    top: scroll.scrollTop,
    windowH: innerHeight,
  };
  scroll.scrollTop = scroll.scrollHeight;
  await new Promise((r) => setTimeout(r, 300));
  const titles = [...document.querySelectorAll('.section-title')];
  const settingsTitle = titles.find((n) => n.textContent.includes('设置'));
  const rect = settingsTitle.getBoundingClientRect();
  const visible = rect.top >= 0 && rect.bottom <= innerHeight;
  const sizeBtns = [...document.querySelectorAll('.size-btn')].map((b) => b.getBoundingClientRect().bottom);
  return {
    before,
    afterScrollTop: scroll.scrollTop,
    settingsVisibleAfterScroll: visible,
    settingsRect: [Math.round(rect.top), Math.round(rect.bottom)],
    lastSizeBtnBottom: Math.round(Math.max(...sizeBtns)),
    windowH: innerHeight,
  };
});

// click a size option and verify it persists
await page.evaluate(() => {
  const scroll = document.querySelector('.content-scroll');
  scroll.scrollTop = scroll.scrollHeight;
});
await page.waitForTimeout(300);
await page.click('.size-btn[data-scale="1"]');
await page.waitForTimeout(800);
out.settings.afterSizeClick = await page.evaluate(() => window.petAPI.settings.get());

for (const mode of ['story', 'endless', 'rush']) {
  await page.evaluate(() => {
    const close = document.getElementById('close-btn');
    close?.click();
  });
  await page.waitForTimeout(500);
  await page.evaluate(() => window.petAPI?.showDashboard?.());
  await page.waitForSelector(`[data-game-mode="${mode}"]`, { state: 'visible', timeout: 20000 });
  await page.click(`[data-game-mode="${mode}"]`);
  await page.waitForFunction(() => {
    const v = document.getElementById('game-view');
    const c = v?.querySelector('canvas');
    return !!c && c.width > 0;
  }, null, { timeout: 90000 });
  await page.waitForTimeout(2500);

  const info = await page.evaluate(() => {
    const btn = document.getElementById('exit-game-btn');
    const exit = btn.getBoundingClientRect();
    const hits = [];
    const all = [...document.querySelectorAll('#game-view *')];
    for (const el of all) {
      if (el === btn || el.contains(btn) || btn.contains(el)) continue;
      const r = el.getBoundingClientRect();
      if (r.width < 6 || r.height < 6) continue;
      if (r.bottom <= 0 || r.top >= innerHeight || r.right <= 0 || r.left >= innerWidth) continue;
      const w = Math.min(r.right, exit.right) - Math.max(r.left, exit.left);
      const h = Math.min(r.bottom, exit.bottom) - Math.max(r.top, exit.top);
      if (w > 4 && h > 4) {
        const cs = getComputedStyle(el);
        if (cs.visibility === 'hidden' || cs.display === 'none' || parseFloat(cs.opacity) < 0.05) continue;
        hits.push(`${el.tagName.toLowerCase()}#${el.id || ''}.${(el.className || '').toString().split(' ')[0]} ${Math.round(w)}x${Math.round(h)}`);
      }
    }
    const corners = [[exit.left + 2, exit.top + 2], [exit.right - 2, exit.top + 2], [exit.left + 2, exit.bottom - 2], [exit.right - 2, exit.bottom - 2], [(exit.left + exit.right) / 2, (exit.top + exit.bottom) / 2]]
      .map(([x, y]) => { const el = document.elementFromPoint(x, y); return el ? (el.id || el.tagName.toLowerCase()) : null; });
    return {
      exitRect: [Math.round(exit.left), Math.round(exit.top), Math.round(exit.right), Math.round(exit.bottom)],
      overlapped: hits.slice(0, 8),
      topmostAtExit: corners,
    };
  });
  out.modes.push({ mode, ...info });
  await page.screenshot({ path: `qa/fix-${mode}.png` });
  await page.keyboard.press('Escape');
  await page.waitForTimeout(3000);
  for (let i = 0; i < 60; i += 1) {
    if (await page.evaluate(() => !!document.querySelector('[data-game-mode="story"]'))) break;
    await page.waitForTimeout(500);
  }
}

console.log(JSON.stringify(out, null, 2));
await browser.close();
