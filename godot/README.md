# Godot 桌面版

Godot 4 原生单机游戏原型。运行时无需额外素材或插件。

## 本地运行

```powershell
godot --path godot
godot --headless --path godot --editor --quit
godot --headless --path godot --script res://tests/simulation_tests.gd
```

## 导出

在 Godot Editor 的 **Editor → Manage Export Templates** 下载当前编辑器版本对应的模板；或查看仓库的 `.github/workflows/godot-build.yml`，了解 CI 下载模板并导出 Windows / Linux 构建的步骤。

```powershell
godot --headless --path godot --export-release "Windows Desktop"
godot --headless --path godot --export-release "Linux/X11"
```

## 本地数据与成就

`GameState` 使用 Godot `ConfigFile` 在 `user://echoes_save.cfg` 保存设置、通关统计和本地成就。Steam 初始化是可选的：默认 `echoes/steam_app_id` 为 `0`，且仓库不附带 GodotSteam 二进制文件。启用前需要自行准备匹配 Godot 4.7.2 的 GodotSteam GDExtension、Steam App ID 和已在 Steamworks 后台创建的成就；未启用时本地进度仍正常保存。
