# 洪荒猎场

原始洪荒题材的单人俯视角生存游戏，使用 Godot 4.7 和 GDScript。

- 游戏工程入口在 [godot/project.godot](godot/project.godot)，用 Godot 打开后按 F5 运行。
- [游戏设计](docs/洪荒猎场-游戏设计.md)记录玩法、首发范围和验收标准。[制作计划](docs/洪荒猎场-24周制作计划.md)记录各阶段交付。
- [0.6.2 验收记录](docs/洪荒猎场-0.6.2验收记录.md)记录存档并发和中断恢复。[0.6.1 验收记录](docs/洪荒猎场-0.6.1验收记录.md)记录首领节奏和四图三档通关。[0.6.0 验收记录](docs/洪荒猎场-0.6.0验收记录.md)保留性能基线。
- 本机导出的游戏包放在 `build/`。Git 跟踪源码、素材和配置。
- 主菜单的「狩猎图鉴」可查看已遇见的野兽、已发现的武器、各猎场难度进度和最近 24 局结果。设置可切换简体中文和英语，并独立调节音乐、音效和屏幕震动。

## 回归检查

先导入资源，再检查猎场、营地交易、波次、存档、模拟手柄和发行界面功能。

```sh
godot --headless --path godot --editor --import --quit
godot --headless --path godot --script res://tests/first_hunt.gd
godot --headless --path godot --script res://tests/world_hunt.gd
godot --headless --path godot --script res://tests/controller_input.gd
godot --headless --path godot --script res://tests/release_features.gd
godot --headless --path godot --script res://tests/save_transactions.gd
godot --headless --path godot --script res://tests/normal_runs.gd -- --all-difficulties
```

macOS 若从官网下载 Godot，可用应用包里的 `Contents/MacOS/Godot` 替换命令中的 `godot`。

在原生窗口运行 `godot --path godot --audio-driver Dummy --script res://tests/peak_render.gd` 可复测 1080p 窗口下的四猎场帧时间。战斗精灵的几何绘制改动后，可用原生 Godot 运行 `res://tests/bake_arena_atlas.gd` 重新生成并导入图集。

## 本地导出

安装与编辑器版本匹配的 Godot 导出模板。在项目「导出」面板选择 `macOS` 或 `Windows x86_64`。Windows 预设会将游戏数据打入一个可执行文件。两端都需要在对应系统运行验收。

音乐的原始音轨随源码提交。需要重制时运行 `python3 tools/generate_music.py`，然后在 Godot 重新导入。
