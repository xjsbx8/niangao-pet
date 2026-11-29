# 年糕桌宠

基于用户提供的粉色 Dome 大头四脚章鱼形象制作的真实 Electron 桌宠。它不是网页链接或装饰按钮：包含透明无边框置顶窗口、托盘、真实鼠标拖拽、右键菜单、贴边探头、提醒、好感度、小屋，以及完整 3D 游戏。

## 已实现

- 独立透明母版与 47 张动作帧，共 9 个状态：待机、眨眼、点击、凝视、投喂芝士、悬浮、提醒、拖拽、贴边。
- 三个角色互动：「突然触动」「投喂芝士」「重力辞职」。角色表情保持平静，动作和厨房行为制造反差。
- 桌宠窗口：置顶、拖拽、贴边、四档大小、鼠标穿透开关、托盘显隐、右键菜单。
- 小屋：角色数据、互动、提醒与设置；游戏最高分沿用原有 localStorage，不与好感度混用。
- 完整游戏：六步烹饪主剧情、随机异变无尽逃生、60 秒节拍 RUSH；包含原音效、视角、HUD、结算与重试。
- Three.js 0.128.0 已随工程本地打包，游戏启动不依赖 CDN。

## 在 Windows x64 上运行源码

建议使用 Node.js 22 或 24、npm 10。不要用手机直接运行 Electron 工程。

```bash
npm ci
npm run preflight
npm run dev
```

`npm run dev` 是源码开发预览，不是安装包。启动后右键年糕可打开菜单；进入「年糕的小屋 → 混沌厨房」选择玩法。

## 在真实 Windows x64 主机上构建 EXE

先完成源码预览与人工体验确认，再运行：

```bash
npm run package:win
```

从 `release/*-win32-x64-ready-to-run/` 内启动年糕桌宠 EXE。EXE 依赖同目录文件，不能只复制单个 EXE。

需要安装版时另行运行：

```bash
npm run make:win
```

安装版未签名，Windows 可能显示 SmartScreen 或未知发布者警告。本源码包不包含已经生成或验证的 Windows EXE、Setup.exe、代码签名或公证。

## 操作

- 左键点击年糕：触发表情包式反馈。
- 拖拽年糕：移动窗口；靠近边缘时触发贴边状态。
- 右键年糕：互动、提醒、小屋、鼠标穿透、隐藏和退出。
- 小屋游戏入口：选择主剧情、无尽逃生或 RUSH，等待本地 3D 引擎初始化后自动进入对应模式。
- 游戏右下角「返回小屋」：结束当前游戏视图并恢复小屋。

## 验证命令

```bash
npm run check
npm test
npm run test:dev-smoke
npm run doctor
```

`check` 包含开发合同、规格、资源链接、UI、体验与 48 个素材的完整检查。当前 QA 证据位于 `qa/`：

- `assets-report.json`：48/48 素材通过。
- `game-e2e-report.json`：真实鼠标、Three.js WebGL、三种玩法与返回小屋记录。
- `project-audit.json`：安全、合同、路径与打包配置审计。
- `pet-window.png`、`dashboard.png`、`game-story.png`、`game-endless.png`、`game-rush.png`：真实 Electron 窗口截图。

在 Windows 完成 `package:win` 后，可继续运行官方打包版回归：

```bash
npm run test:e2e
npm run test:soak
```

发布前仍应按 `qa/manual-checklist.md` 做真人验收；60 分钟发布稳定性使用 `npm run test:soak:release`。

## 重新生成桌宠游戏模块

原始单文件游戏保存在 `game-source/3d_deluxe_chaos.html`。转换脚本会将内联按钮事件改为白名单动作、接入本地 Three.js，并生成 CSP 兼容的异步游戏模块：

```bash
python tools/integrate-game.py \
  --source game-source/3d_deluxe_chaos.html \
  --dashboard src/renderer/dashboard/index.html \
  --output src/renderer/dashboard
```

转换后必须重新执行 `npm run check`、`npm test` 和真实游戏回归。不要直接修改受模板合同保护的主进程、preload、共享协议、Forge 配置或 QA 文件。

## 当前验证边界

- 已在 Linux 云主机完成真实 Electron 三窗口启动、真实鼠标事件、SwiftShader WebGL、三玩法启动与返回、renderer 零错误及扩展稳定性采样。
- 当前自动化截图为 520×700 全窗口游戏视图。云主机未允许操作系统全屏，Windows 真机全屏、硬件 WebGL、多显示器、DPI、托盘与 EXE 生命周期仍需复验。
- 本包是可构建、可运行、带完整游戏和 QA 证据的源码工程，不冒充 Windows 可执行交付包。

第三方、参考项目与角色素材说明见 `NOTICE.md`。
