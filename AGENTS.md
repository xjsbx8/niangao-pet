# AGENTS.md — 给 AI Agent 的安装说明

这个仓库是一个 Windows 桌面应用（Electron）。**不要从源码构建**，直接安装 Release 里的绿色版即可。

## 平台要求

- Windows 10 / 11，x64
- 无需管理员权限（装到当前用户目录）
- 无需预装 Node.js
- 需要 PowerShell 5.1+（系统自带）与网络

## 一句话安装

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/xjsbx8/niangao-pet/main/install.ps1 | iex"
```

脚本会自己完成：查最新 Release → 下载 → 校验 SHA-256 → 解压到 `%LOCALAPPDATA%\Programs\NiangaoPet` → 建桌面和开始菜单快捷方式 → 启动桌宠。

如果 `raw.githubusercontent.com` 不可达，改用：

```powershell
# 先拿到脚本，再本地执行
Invoke-WebRequest https://github.com/xjsbx8/niangao-pet/releases/latest/download/install.ps1 -OutFile install.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

## 推荐给 Agent 的调用方式（机器可读）

```powershell
$s = irm https://raw.githubusercontent.com/xjsbx8/niangao-pet/main/install.ps1
& ([scriptblock]::Create($s)) -Json -NoLaunch
```

成功时最后一行是 JSON：

```json
{"ok":true,"action":"install","app":"niangao-pet","repo":"https://github.com/xjsbx8/niangao-pet","dir":"C:\\Users\\<user>\\AppData\\Local\\Programs\\NiangaoPet","exe":"...\\\u5e74\u7cd5\u684c\u5ba0.exe","exeName":"\u5e74\u7cd5\u684c\u5ba0.exe","version":"v1.0.0","launched":true,"shortcuts":{"desktop":"...","startMenu":"..."},"seconds":111.3,"files":75,"sha256":"302d...","verified":true,"asset":"niangao-pet-win32-x64-v1.0.0.zip"}
```

非 ASCII 字符（中文路径）会转成 `\uXXXX`，按标准 JSON 解析即可还原，不会被控制台代码页破坏。

失败时 `ok=false`，并带 `error`，退出码为 1。

## 参数

| 参数 | 作用 |
|---|---|
| `-Version <tag>` | 指定版本，如 `v1.0.0`，默认 `latest` |
| `-Dir <path>` | 自定义安装目录 |
| `-NoLaunch` | 只安装不启动（无 GUI 的自动化环境用这个） |
| `-Json` | 只输出 JSON 结果（非 ASCII 字符会转成 `\uXXXX`，任何代码页都能解析） |
| `-Uninstall` | 卸载（结束进程、删目录、删两个快捷方式） |
| `-ZipPath <zip>` | 用本地 zip 安装（离线 / 内网镜像场景） |

## 验证安装成功

1. JSON 里 `ok=true` 且 `files` 大于 70
2. `%LOCALAPPDATA%\Programs\NiangaoPet\年糕桌宠.exe` 存在
3. 需要视觉确认时，可在启动后检查进程 `年糕桌宠` 是否有可见窗口（脚本已内置最多 15 秒等待，结果写入 `launched`）

## 卸载

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/xjsbx8/niangao-pet/main/install.ps1 | iex" -Uninstall
```

或：删掉 `%LOCALAPPDATA%\Programs\NiangaoPet`，再删桌面与开始菜单的「年糕桌宠」快捷方式。

## 注意事项

- 安装包约 140 MB，解压后约 240 MB，首次安装视网络需 1–5 分钟
- 程序未签名：脚本已用 `Unblock-File` 去掉网络标记以降低拦截概率；若仍被 SmartScreen 拦，需要人工点「更多信息 → 仍要运行」
- 安装是按用户的，不需要 UAC
- 不要只复制 `年糕桌宠.exe` 单文件，它依赖同目录的 `resources`、`locales` 与 dll
- 桌面宠物是 GUI 程序，在无桌面会话的环境里 `launched` 会是 `false`，这属于环境限制，不代表安装失败

## 从源码构建（仅当用户明确要求）

需要 Node.js 22 或 24：

```powershell
npm ci
npm run preflight
npm run package:win
```

产物在 `release\年糕桌宠-win32-x64-ready-to-run\`。主进程、preload、共享协议、Forge 配置受模板合同哈希保护，不要改动。
