# 第三方与参考项目说明

## 本地运行依赖

- Three.js 0.128.0：MIT License。运行文件为 `src/renderer/dashboard/vendor/three.min.js`，完整许可证为同目录 `THREE-LICENSE`。游戏初始化使用该本地副本，不依赖 CDN。
- Electron 及其他 npm 依赖：版本与完整性以 `package.json`、`package-lock.json` 和 Electron 校验文件为准，各依赖许可证保留在其包内。

## 桌宠架构参考

以下项目只用于研究透明置顶窗口、拖拽、托盘、状态动画、主进程与沙箱 renderer 分离等实现思路；本工程没有复制其源代码：

- `jadyssey/dsh-desk-pet`：https://github.com/jadyssey/dsh-desk-pet （MIT）
- `OpenPetsHQ/openpets`：https://github.com/OpenPetsHQ/openpets （MIT）

参考项目的许可证不覆盖本工程。脚手架生成的 `package.json` 保持 `UNLICENSED`，没有擅自改成 MIT 或 Apache。

## 用户角色与游戏

- 粉色 Dome 大头四脚章鱼形象来自用户上传素材。独立透明母版与 47 张局部动作帧均在本工程内，未使用近似程序五官替代。
- 《章鱼小厨 3D · 魔性混沌厨房》为本任务中形成的游戏代码，已接入小屋 renderer。原游戏最高分仍使用其既有 localStorage；桌宠设置、好感度和提醒由主进程分别原子持久化。
- 未启用全局打字监听、自动行走或文件口袋；不会采集键值，也不需要账号或联网 AI 服务。
