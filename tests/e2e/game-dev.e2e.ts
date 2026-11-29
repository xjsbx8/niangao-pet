import assert from 'node:assert/strict';
import { mkdir, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { chromium, type Browser, type Page } from 'playwright';

const endpoint = process.env.PET_GAME_CDP || 'http://127.0.0.1:9333';
const qaDirectory = path.resolve('qa');
const errors: string[] = [];
const evidence: Array<Record<string, unknown>> = [];
const soakMs = Number(process.env.PET_GAME_SOAK_MS || '0');

async function connect(): Promise<Browser> {
  const deadline = Date.now() + 90_000;
  while (Date.now() < deadline) {
    try {
      return await chromium.connectOverCDP(endpoint, { timeout: 2_000 });
    } catch {
      await new Promise((resolve) => setTimeout(resolve, 250));
    }
  }
  throw new Error(`Electron CDP did not become ready: ${endpoint}`);
}

function pages(browser: Browser): Page[] {
  return browser.contexts().flatMap((context) => context.pages());
}

async function waitForWindows(browser: Browser): Promise<{ pet: Page; dashboard: Page }> {
  const deadline = Date.now() + 60_000;
  while (Date.now() < deadline) {
    const current = pages(browser);
    const pet = current.find((page) => page.url().includes('/pet_window/'));
    const dashboard = current.find((page) => page.url().includes('/dashboard_window/'));
    if (pet && dashboard) {
      await Promise.all([pet.waitForLoadState(), dashboard.waitForLoadState()]);
      return { pet, dashboard };
    }
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
  throw new Error('Pet and dashboard renderers were not created');
}

async function waitForDashboard(dashboard: Page): Promise<void> {
  await dashboard.waitForFunction(() => {
    const name = document.getElementById('pet-name')?.textContent;
    const avatar = document.getElementById('pet-avatar-image') as HTMLImageElement | null;
    return Boolean(window.petAPI) && name === '年糕' && Boolean(avatar?.naturalWidth);
  }, undefined, { timeout: 30_000 });
}

async function webglEvidence(dashboard: Page): Promise<Record<string, unknown>> {
  return dashboard.evaluate(() => {
    const canvas = document.querySelector('#webgl-stage canvas') as HTMLCanvasElement | null;
    if (!canvas) return { canvas: false };
    const gl = (canvas.getContext('webgl2') || canvas.getContext('webgl')) as WebGLRenderingContext | null;
    return {
      canvas: true,
      width: canvas.width,
      height: canvas.height,
      context: Boolean(gl),
      contextLost: gl?.isContextLost() ?? true,
      fullscreen: Boolean(document.fullscreenElement),
    };
  });
}

async function runMode(
  dashboard: Page,
  mode: 'story' | 'endless' | 'rush',
  visibleSelector: string,
): Promise<void> {
  await dashboard.locator(`[data-game-mode="${mode}"]`).click();
  await dashboard.waitForFunction(() => {
    const gameView = document.getElementById('game-view');
    const loading = document.getElementById('loading-pill');
    return Boolean((window as unknown as { Game?: unknown }).Game)
      && gameView && !gameView.hidden
      && loading?.classList.contains('fade-out')
      && Boolean(document.querySelector('#webgl-stage canvas'));
  }, undefined, { timeout: 60_000 });
  await dashboard.locator(visibleSelector).waitFor({ state: 'visible', timeout: 15_000 });
  const gl = await webglEvidence(dashboard);
  assert.equal(gl.canvas, true, `${mode}: WebGL canvas missing`);
  assert.equal(gl.context, true, `${mode}: real WebGL context missing`);
  assert.equal(gl.contextLost, false, `${mode}: WebGL context lost`);
  assert.ok(Number(gl.width) > 0 && Number(gl.height) > 0, `${mode}: empty WebGL canvas`);

  const detail: Record<string, unknown> = { mode, webgl: gl };
  if (mode === 'story') {
    assert.equal(await dashboard.locator('#cook-action-btn').getAttribute('data-game-action'), 'Game.triggerCookQuickAction()');
    await dashboard.locator('#cook-action-btn').click();
    detail.cookAction = await dashboard.locator('#cook-step-title').textContent();
  } else if (mode === 'endless') {
    detail.mission = await dashboard.locator('#mission-title').textContent();
    detail.mutationDescription = await dashboard.locator('#mission-desc').textContent();
    assert.match(String(detail.mission), /第 1 波/);
  } else {
    await dashboard.waitForFunction(() => Number(document.getElementById('rush-time')?.textContent) < 60, undefined, { timeout: 15_000 });
    const before = Number(await dashboard.locator('#rush-time').textContent());
    await dashboard.waitForTimeout(650);
    const after = Number(await dashboard.locator('#rush-time').textContent());
    assert.ok(after < before, `RUSH timer did not advance: ${before} -> ${after}`);
    detail.timerBefore = before;
    detail.timerAfter = after;
  }
  await dashboard.screenshot({ path: path.join(qaDirectory, `game-${mode}.png`) });
  evidence.push(detail);
  await dashboard.locator('#exit-game-btn').click();
  await waitForDashboard(dashboard);
  assert.equal(await dashboard.locator('#game-view').isHidden(), true, `${mode}: game view did not close`);
}

async function main(): Promise<void> {
  await mkdir(qaDirectory, { recursive: true });
  const browser = await connect();
  try {
    const { pet, dashboard } = await waitForWindows(browser);
    await pet.reload();
    await pet.waitForLoadState();
    for (const page of [pet, dashboard]) {
      page.on('pageerror', (error) => errors.push(`pageerror: ${error.message}`));
      page.on('console', (message) => {
        if (message.type() === 'error') errors.push(`console: ${message.text()}`);
      });
    }
    await pet.waitForFunction(() => {
      const image = document.querySelector('#pet-container img') as HTMLImageElement | null;
      return Boolean(window.petAPI) && Boolean(image?.naturalWidth);
    }, undefined, { timeout: 30_000 });
    const petImage = await pet.evaluate(() => {
      const image = document.querySelector('#pet-container img') as HTMLImageElement;
      return { naturalWidth: image.naturalWidth, naturalHeight: image.naturalHeight, state: document.getElementById('pet-container')?.dataset.state };
    });
    assert.ok(petImage.naturalWidth > 0 && petImage.naturalHeight > 0);
    await pet.evaluate(() => {
      const container = document.getElementById('pet-container')!;
      const log: string[] = [];
      for (const type of ['click', 'pointerdown', 'pointermove', 'pointerup']) {
        container.addEventListener(type, () => log.push(type));
      }
      container.addEventListener('contextmenu', (event) => {
        log.push('contextmenu');
        event.preventDefault();
        event.stopImmediatePropagation();
      }, { capture: true });
      (window as unknown as { __gamePetMouse?: string[] }).__gamePetMouse = log;
    });
    const petBounds = await pet.locator('#pet-container').boundingBox();
    assert.ok(petBounds, 'pet bounds are required for real mouse events');
    const center = { x: petBounds.x + petBounds.width / 2, y: petBounds.y + petBounds.height / 2 };
    await pet.mouse.click(center.x, center.y);
    await pet.waitForFunction(() => document.getElementById('pet-container')?.dataset.state !== 'idle');
    await pet.mouse.click(center.x, center.y, { button: 'right' });
    await pet.mouse.move(center.x, center.y);
    await pet.mouse.down();
    await pet.mouse.move(center.x + 24, center.y + 16, { steps: 4 });
    await pet.mouse.up();
    const mouseEvents = await pet.evaluate(() => (window as unknown as { __gamePetMouse?: string[] }).__gamePetMouse ?? []);
    for (const type of ['click', 'contextmenu', 'pointerdown', 'pointermove', 'pointerup']) {
      assert.ok(mouseEvents.includes(type), `missing real mouse event: ${type}`);
    }
    await pet.waitForFunction(() => document.getElementById('pet-container')?.dataset.state === 'idle', undefined, { timeout: 15_000 });
    evidence.push({ realMouseEvents: mouseEvents });
    await pet.screenshot({ path: path.join(qaDirectory, 'pet-window.png') });
    await pet.evaluate(() => window.petAPI!.window.showDashboard());
    if (await dashboard.locator('#game-view').isVisible()) {
      await dashboard.locator('#exit-game-btn').click();
    }
    await waitForDashboard(dashboard);
    assert.equal(await dashboard.locator('[data-game-mode]').count(), 3);
    await dashboard.screenshot({ path: path.join(qaDirectory, 'dashboard.png') });

    await runMode(dashboard, 'story', '#cook-bar');
    await runMode(dashboard, 'endless', '#mission-toast');
    await runMode(dashboard, 'rush', '#rush-ui');
    if (soakMs > 0) {
      const startedAt = Date.now();
      let samples = 0;
      while (Date.now() - startedAt < soakMs) {
        await pet.waitForTimeout(1_000);
        const alive = await pet.evaluate(() => {
          const image = document.querySelector('#pet-container img') as HTMLImageElement | null;
          return Boolean(window.petAPI) && Boolean(image?.naturalWidth) && document.readyState === 'complete';
        });
        assert.equal(alive, true, 'pet renderer became unavailable during soak');
        assert.equal(await dashboard.evaluate(() => Boolean(window.petAPI) && document.readyState === 'complete'), true);
        samples += 1;
      }
      evidence.push({ soak: { requestedMs: soakMs, actualMs: Date.now() - startedAt, samples, petAlive: true, dashboardAlive: true } });
    }
    assert.deepEqual(errors, [], `Renderer errors: ${errors.join('\n')}`);
    const report = { ok: true, petImage, modes: evidence, rendererErrors: errors };
    await writeFile(path.join(qaDirectory, 'game-e2e-report.json'), `${JSON.stringify(report, null, 2)}\n`, 'utf8');
    await pet.evaluate(() => (window as unknown as { __petE2E?: { quit(): void } }).__petE2E?.quit());
    console.log(`GAME_E2E_PASS realWebGL=true modes=story,endless,rush returnToDashboard=true rendererErrors=0 soakMs=${soakMs}`);
  } catch (error) {
    await writeFile(path.join(qaDirectory, 'game-e2e-report.json'), `${JSON.stringify({ ok: false, error: String(error), modes: evidence, rendererErrors: errors }, null, 2)}\n`, 'utf8');
    throw error;
  } finally {
    await browser.close().catch(() => {});
  }
}

void main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
