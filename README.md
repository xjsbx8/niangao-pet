# 年糕桌宠

一只真的住在 Windows 桌面上的粉色章鱼：透明置顶、可拖拽、会眨眼会贴边，还内置一整套 3D 混沌厨房。

不是网页，也不是浏览器套壳——Electron 原生透明窗口 + 托盘 + 真实鼠标事件，游戏用本地 Three.js 渲染，断网也能玩。

## 下载即用（Windows 10/11 x64）

1. 打开 [Releases](https://github.com/xjsbx8/niangao-pet/releases/latest)，下载 `niangao-pet-win32-x64-v1.0.0.zip`（140.8 MB）
2. 解压到任意目录（**不要只把 exe 单独拷出来**，它依赖同目录的 dll 和 resources）
3. 双击 `年糕桌宠.exe`
4. 首次运行若出现 SmartScreen「未知发布者」，点「更多信息 → 仍要运行」（未做代码签名）

无需安装 Node.js，无需联网。卸载就是删掉整个目录。

### 一句话安装（也可以直接让 AI Agent 装）

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/xjsbx8/niangao-pet/main/install.ps1 | iex"
```

脚本自动完成下载、SHA-256 校验、解压、建快捷方式、启动；重复执行就是原地升级。

- 只装不启动：加 `-NoLaunch`
- 只要机器可读结果：`-Json`
- 卸载：`-Uninstall`

给 Agent 的完整说明（参数、返回的 JSON、验证与失败处理）见 [AGENTS.md](AGENTS.md)。

| | |
|---|---|
| ![](docs/screenshots/pet.png) | ![](docs/screenshots/story.png) |
| 桌面上的年糕 | 六步烹饪主剧情 |
| ![](docs/screenshots/endless.png) | ![](docs/screenshots/rush.png) |
| 无尽逃生 | 60 秒魔性大乱炖 |

## 它能做什么

- 透明无边框置顶窗口，托盘常驻；拖拽移动，靠近屏幕边缘会探头贴边
- 9 个状态、47 张动作帧：待机、眨眼、点击、凝视、投喂芝士、悬浮、提醒、拖拽、贴边；表情始终平静，动作很离谱
- 三个互动：「突然触动」「投喂芝士」「重力辞职」
- 右键菜单：互动、提醒、小屋、鼠标穿透、隐藏、退出
- 小屋：好感度、心情、今日互动、陪伴时长、四档大小、置顶与穿透开关
- 三个游戏，全部复用同一套 3D 厨房：
  - **六步主剧情**：点火、搅散、翻炒、拉丝、嗦面、洗盘，做完一份芝士火鸡面年糕
  - **无尽逃生**：随机异变、逐波升级，看年糕在失控厨房里苟活
  - **60 秒魔性大乱炖**：节拍落料、连击、偷菜、糊锅惩罚
- 一键返回：游戏左上角「← 返回小屋」或直接按 `Esc`

## 操作

- 左键点年糕：表情包式反馈
- 拖拽：移动窗口，松手后可能贴边
- 右键：打开菜单
- 小屋 → 混沌厨房：选玩法，等本地 3D 引擎初始化后自动进入
- 游戏里 `Esc` 或左上角「← 返回小屋」：退回小屋

## 从源码运行

需要 Node.js 22 或 24、npm 10，仅支持桌面系统，不要试图在手机上跑 Electron。

```bash
npm ci
npm run preflight
npm run dev
```

## 自己打包

```bash
npm run package:win        # 绿色版，产物在 release/*-win32-x64-ready-to-run/
npm run make:win           # 可选：生成安装包
```

打包产物目录必须整体分发，不能只拷 exe。

## 验证

```bash
npm run check          # 合同、spec、资源链接、UI、体验、48 张素材
npm test               # 单元测试
npm run test:dev-smoke # 开发态冒烟
npm run test:e2e       # 打包版回归：真实鼠标 / 托盘 / 单实例 / 退出
npm run test:soak      # 长时间稳定性采样
```

当前状态：`check` 全绿（素材 48/48），打包版 E2E 通过（启动、真实鼠标事件、三窗口、托盘、互动、设置持久化、隐藏显示、退出、单实例），在 Intel Iris Xe 核显的 Windows 机器上三种玩法均跑通真实 WebGL（ANGLE/D3D11）。

## 重新生成游戏模块

原始单文件游戏在 `game-source/3d_deluxe_chaos.html`。转换脚本把内联事件改成白名单动作、接入本地 Three.js，输出 CSP 兼容的异步模块：

```bash
python tools/integrate-game.py \
  --source game-source/3d_deluxe_chaos.html \
  --dashboard src/renderer/dashboard/index.html \
  --output src/renderer/dashboard
```

改完必须重跑 `npm run check`、`npm test` 和游戏回归。主进程、preload、共享协议、Forge 配置和 QA 文件受模板合同哈希保护，不要绕过。

## 已知边界

- EXE 未签名，可能出现 SmartScreen 提示
- 只做了 Windows x64 目标，macOS 构建已关闭
- 全屏依赖系统授权，默认是窗口化全屏
- 未实现开机自启

## 许可与致谢

- 角色形象、动作帧与游戏内容版权归作者所有，仓库公开仅供下载运行与学习参考，转载或商用请先联系作者。
- Three.js 0.128.0：MIT，随工程本地打包，许可证见 `src/renderer/dashboard/vendor/THREE-LICENSE`。
- 桌宠架构参考（仅研究思路，未复制代码）：[jadyssey/dsh-desk-pet](https://github.com/jadyssey/dsh-desk-pet)、[OpenPetsHQ/openpets](https://github.com/OpenPetsHQ/openpets)，均为 MIT。
- 脚手架生成的 `package.json` 保持 `UNLICENSED`。详见 `NOTICE.md`。
