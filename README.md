# 虚空回响 · Echoes of the Void

一款关于时间、声音与观测的单人潜行动作原型。黑暗中的猎手会听见你的脚步和枪声；改变自己的过去、制造声波、再把自己一分为二，走出静默区。

> 项目包含可立即运行的浏览器原型，以及正在完善的 Godot 4 桌面版。它不是已上架的 Steam 成品；仅凭检索无法证明玩法“从未有人做过”，本项目实现的是这三种机制的特定组合。

## Godot 4 桌面版

需要 Godot 4.7.2，项目位于 [`godot/`](./godot/)。

```powershell
godot --path godot
godot --headless --path godot --editor --quit
```

使用 `project.godot` 中的导出预设生成 Windows / Linux 桌面构建；导出前需在 Godot Editor 下载对应的 Export Templates：

```powershell
godot --headless --path godot --export-release "Windows Desktop" ../build/windows/EchoesOfTheVoid.exe
godot --headless --path godot --export-release "Linux/X11" ../build/linux/EchoesOfTheVoid.x86_64
```

输出位置为仓库根目录下的 `build/windows/` 与 `build/linux/`。GitHub Actions 会执行脚本解析、短时启动检查并导出两个平台的构建。

### 桌面版功能

- **时间回溯**：按住 `R` 倒带最多五秒，松开后生成重走路线并重放射击的回响。
- **声波感知 / 反击**：`E` 扩散声波；近距离击退敌人、远距离引敌并短暂照出黑暗中的目标。
- **量子叠加态**：`Q` 在角色另一侧建立分身；猎手观察到任一位置时叠加态坍缩。
- **递进战役**：三个区域逐步增加猎手数量、视野、速度与听觉范围；通关第三个区域后开启难度递增的虚空轮回。
- **评级与奖励**：按时间、生命、警戒、击倒数和回响命中结算 C—S 级评分；获得共鸣币，在工坊购买额外生命、回溯时长或声波冷却升级。
- **更严格的潜行**：敌人只在近距离或短暂声波显形时可见，扫描窗口随区域与轮回缩短；脚步声和枪声会吸引更远的猎手。
- **存档与设置**：本机 `user://echoes_save.cfg` 保存战役进度、虚空轮回、总分、共鸣币、永久升级、音量、画面震动、手柄灵敏度与成就。
- **键盘 / 手柄**：WASD、方向键或左摇杆移动；鼠标或右摇杆瞄准；右肩键开火，Y 回溯，B 声波，X 量子态，Start 暂停。
- **原创音画**：游戏场景以 Godot 2D 绘制；短音效和低频环境氛围由运行时合成，不需要外部资源。
- **Steam 成就桥接**：未安装 GodotSteam 或未配置 App ID 时保持离线可玩、使用本地成就存档。

### Steamworks 配置边界

`godot/scripts/steam_bridge.gd` 提供可选的 GodotSteam 运行时接入；仓库不包含 Steamworks SDK、GodotSteam 二进制插件、Steam App ID 或商店凭据。要真正启用 Steam 成就，需要自行安装与当前 Godot 版本匹配的 GodotSteam GDExtension、配置 Steam App ID，并在 Steamworks 后台创建以下 API 名称：

- `first_escape`
- `echo_strike`
- `observer_effect`
- `perfect_signal`

不应把个人凭据或未公开的 Steamworks 密钥提交进仓库。商店页面、定价、发行包签名及 Steam 上架仍需发行者自行完成。

## 浏览器原型

仓库根目录的 `index.html` 仍保留原生 Canvas 版本，方便快速体验与对比玩法。需要 Node.js 18 或更新版本；无需安装 npm 依赖：

```powershell
npm test
python -m http.server 4173
```

访问 `http://localhost:4173`。Godot 桌面版的快速解析与启动检查由 CI 自动执行。

## 操作

| 输入 | 操作 |
| --- | --- |
| `W A S D` / 方向键 / 左摇杆 | 移动 |
| 鼠标 / 右摇杆 | 瞄准 |
| 鼠标左键 / 手柄右肩键 | 射击 |
| 按住 `R` / 手柄 `Y` | 最多倒带五秒并生成射击回放 |
| `E` / 手柄 `B` | 声波反击与感知 |
| `Q` / 手柄 `X` | 建立或解除量子分身 |
| `Esc` / 手柄 `Start` | 暂停 |

## GitHub 参考

调研了以下开源项目的 Canvas 结构、潜行游戏敌人状态机和程序化音频等实现思路；本项目的规则、代码与音画为独立实现，没有复制其游戏代码或素材：

- [Mrwoady-hub/breach-loop](https://github.com/Mrwoady-hub/breach-loop)：原生 Canvas 潜行原型，展示敌人巡逻 / 调查 / 追逐状态与程序化音效。
- [Argzero/Granama](https://github.com/Argzero/Granama)：JavaScript Canvas 俯视角射击游戏，用于参考轻量 2D 渲染原型的项目形态。
