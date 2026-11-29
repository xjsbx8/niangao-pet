import spec from '../../../pet-spec.json';
import type { PetSpec, PetStats, Settings, InteractionSpec } from '../../shared/contracts';
import './index.css';

// Bundle the approved transparent identity and all 47 animation frames.
const petAssets = require.context('../../assets/pet', true, /\.png$/);
const petAvatar = document.getElementById('pet-avatar-image') as HTMLImageElement;
petAvatar.src = petAssets('./core-ip.png') as string;

const petSpec = spec as PetSpec;
document.title = `${petSpec.character.displayName}的小屋`;

// 设置主题色
const theme = petSpec.experience.theme;
document.documentElement.style.setProperty('--primary', theme.primary);
document.documentElement.style.setProperty('--accent', theme.accent);
document.documentElement.style.setProperty('--background', theme.background);
document.documentElement.style.setProperty('--surface', theme.surface);
document.documentElement.style.setProperty('--text', theme.text);
document.documentElement.style.setProperty('--muted', theme.muted);
document.documentElement.style.setProperty('--radius', `${theme.cornerRadius}px`);

// 设置宠物信息
document.getElementById('pet-name')!.textContent = petSpec.character.displayName;
document.getElementById('pet-personality')!.textContent = petSpec.character.personality.join('、');

const closeBtn = document.getElementById('close-btn') as HTMLButtonElement;
const affectionEl = document.getElementById('affection') as HTMLDivElement;
const moodEl = document.getElementById('mood') as HTMLDivElement;
const todayInteractionsEl = document.getElementById('today-interactions') as HTMLDivElement;
const companionMinutesEl = document.getElementById('companion-minutes') as HTMLDivElement;
const interactionsList = document.getElementById('interactions-list') as HTMLDivElement;
const toggleAlwaysOnTop = document.getElementById('toggle-always-on-top') as HTMLDivElement;
const toggleClickThrough = document.getElementById('toggle-click-through') as HTMLDivElement;
const sizeSelector = document.getElementById('size-selector') as HTMLDivElement;

let currentSettings: Settings | null = null;

type GameMode = 'story' | 'endless' | 'rush';
interface DesktopGame {
  beginMainStory(): void;
  startEscapeChapter(): void;
  startRushMode(): void;
}

const dashboard = document.getElementById('dashboard') as HTMLDivElement;
const gameView = document.getElementById('game-view') as HTMLDivElement;
const gameModes = document.getElementById('game-modes') as HTMLDivElement;
const gameLaunchStatus = document.getElementById('game-launch-status') as HTMLDivElement;
const exitGameBtn = document.getElementById('exit-game-btn') as HTMLButtonElement;
let gameModulePromise: Promise<unknown> | null = null;
let gameLaunchStarted = false;

function loadGameRuntime(): Promise<unknown> {
  if (!gameModulePromise) {
    // @ts-expect-error The validated game is plain JavaScript bundled as an async chunk.
    gameModulePromise = import('./game-runtime');
  }
  return gameModulePromise;
}

function waitForGameReady(timeoutMs = 45000): Promise<DesktopGame | null> {
  const startedAt = Date.now();
  return new Promise((resolve) => {
    const poll = (): void => {
      const candidate = (window as unknown as { Game?: DesktopGame }).Game;
      const ready = document.getElementById('loading-pill')?.classList.contains('fade-out') ?? false;
      if (candidate && ready) {
        resolve(candidate);
      } else if (Date.now() - startedAt >= timeoutMs) {
        resolve(null);
      } else {
        window.setTimeout(poll, 100);
      }
    };
    poll();
  });
}

async function launchGame(mode: GameMode): Promise<void> {
  if (gameLaunchStarted) return;
  gameLaunchStarted = true;
  gameModes.querySelectorAll('button').forEach((button) => { button.disabled = true; });
  gameLaunchStatus.textContent = '正在加载完整 3D 厨房…';
  dashboard.hidden = true;
  gameView.hidden = false;
  document.title = '年糕的混沌厨房';
  if (gameView.requestFullscreen) {
    void gameView.requestFullscreen().catch(() => undefined);
  }
  try {
    await loadGameRuntime();
    const game = await waitForGameReady();
    if (!game) throw new Error('3D engine did not become ready');
    if (mode === 'story') game.beginMainStory();
    else if (mode === 'endless') game.startEscapeChapter();
    else game.startRushMode();
  } catch (error) {
    const loadingTitle = document.getElementById('loading-title');
    const loadingSub = document.getElementById('loading-sub');
    if (loadingTitle) loadingTitle.textContent = '3D 厨房暂未启动';
    if (loadingSub) loadingSub.textContent = '请检查网络与 WebGL 硬件加速，或返回小屋后重试。';
    gameLaunchStatus.textContent = '启动失败，请重试';
    gameModes.querySelectorAll('button').forEach((button) => { button.disabled = false; });
    gameLaunchStarted = false;
    console.warn('Game launch did not complete:', error);
  }
}

gameModes.addEventListener('click', (event) => {
  const target = event.target instanceof Element ? event.target.closest('[data-game-mode]') : null;
  const mode = target?.getAttribute('data-game-mode');
  if (mode === 'story' || mode === 'endless' || mode === 'rush') void launchGame(mode);
});

exitGameBtn.addEventListener('click', () => window.location.reload());

// Esc 随时退出 3D 厨房回到小屋
document.addEventListener('keydown', (event) => {
  if (event.key !== 'Escape') return;
  if (gameView.hidden) return;
  event.preventDefault();
  window.location.reload();
});

// 加载互动列表
async function loadInteractions(): Promise<void> {
  try {
    const interactions = await window.petAPI?.interactions.list();
    if (!interactions) return;

    interactionsList.replaceChildren();
    for (const interaction of interactions) {
      const btn = document.createElement('button');
      btn.className = 'interaction-btn';
      const emoji = document.createElement('span');
      emoji.textContent = interaction.emoji;
      const label = document.createElement('span');
      label.textContent = interaction.label;
      btn.append(emoji, label);
      btn.addEventListener('click', async () => {
        try {
          await window.petAPI?.interactions.trigger(interaction.id);
        } catch (error) {
          console.error('Failed to trigger interaction:', error);
        }
      });
      interactionsList.appendChild(btn);
    }
  } catch (error) {
    console.error('Failed to load interactions:', error);
  }
}

// 加载设置
async function loadSettings(): Promise<void> {
  try {
    const settings = await window.petAPI?.settings.get();
    if (!settings) return;
    currentSettings = settings;

    // 更新开关状态
    if (settings.alwaysOnTop) {
      toggleAlwaysOnTop.classList.add('active');
    } else {
      toggleAlwaysOnTop.classList.remove('active');
    }

    if (settings.clickThrough) {
      toggleClickThrough.classList.add('active');
    } else {
      toggleClickThrough.classList.remove('active');
    }

    // 更新大小选择
    const sizeBtns = sizeSelector.querySelectorAll('.size-btn');
    sizeBtns.forEach((btn) => {
      const scale = parseFloat((btn as HTMLElement).dataset.scale || '1');
      if (Math.abs(scale - settings.petScale) < 0.01) {
        btn.classList.add('active');
      } else {
        btn.classList.remove('active');
      }
    });
  } catch (error) {
    console.error('Failed to load settings:', error);
  }
}

// 加载统计数据
async function loadStats(): Promise<void> {
  try {
    const stats = await window.petAPI?.interactions.stats();
    if (!stats) return;
    updateStats(stats);
  } catch (error) {
    console.error('Failed to load stats:', error);
  }
}

function updateStats(stats: PetStats): void {
  affectionEl.textContent = String(stats.affection);
  moodEl.textContent = String(stats.mood);
  todayInteractionsEl.textContent = String(stats.todayInteractions);
  const unit = document.createElement('small');
  unit.textContent = '分钟';
  companionMinutesEl.replaceChildren(String(stats.companionMinutes), unit);
}

// 关闭按钮
closeBtn.addEventListener('click', async () => {
  await window.petAPI?.window.hideDashboard();
});

// 置顶开关
toggleAlwaysOnTop.addEventListener('click', async () => {
  if (!currentSettings) return;
  const newVal = !currentSettings.alwaysOnTop;
  try {
    await window.petAPI?.settings.update({ alwaysOnTop: newVal });
    currentSettings.alwaysOnTop = newVal;
    if (newVal) {
      toggleAlwaysOnTop.classList.add('active');
    } else {
      toggleAlwaysOnTop.classList.remove('active');
    }
  } catch (error) {
    console.error('Failed to update setting:', error);
  }
});

// 鼠标穿透开关
toggleClickThrough.addEventListener('click', async () => {
  if (!currentSettings) return;
  const newVal = !currentSettings.clickThrough;
  try {
    await window.petAPI?.settings.update({ clickThrough: newVal });
    currentSettings.clickThrough = newVal;
    if (newVal) {
      toggleClickThrough.classList.add('active');
    } else {
      toggleClickThrough.classList.remove('active');
    }
  } catch (error) {
    console.error('Failed to update setting:', error);
  }
});

// 大小选择
sizeSelector.addEventListener('click', async (e) => {
  const target = e.target as HTMLElement;
  if (!target.classList.contains('size-btn')) return;
  if (!currentSettings) return;

  const scale = parseFloat(target.dataset.scale || '1');
  try {
    await window.petAPI?.settings.update({ petScale: scale });
    currentSettings.petScale = scale;

    const sizeBtns = sizeSelector.querySelectorAll('.size-btn');
    sizeBtns.forEach((btn) => btn.classList.remove('active'));
    target.classList.add('active');
  } catch (error) {
    console.error('Failed to update pet scale:', error);
  }
});

// 监听统计数据更新
window.petAPI?.events.onStats((stats: PetStats) => {
  updateStats(stats);
});

// 初始化
async function init(): Promise<void> {
  await loadInteractions();
  await loadSettings();
  await loadStats();
}

init();
