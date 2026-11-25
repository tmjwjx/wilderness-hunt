# 洪荒猎场

原始洪荒题材的单人俯视角生存游戏，使用 Godot 4.7 和 GDScript。

- 游戏工程入口在 [godot/project.godot](godot/project.godot)，用 Godot 打开后按 F5 运行。
- [游戏设计](docs/洪荒猎场-游戏设计.md)记录玩法、首发范围和验收标准。[制作计划](docs/洪荒猎场-24周制作计划.md)记录各阶段交付。
- 本机导出的游戏包放在 `build/`。Git 跟踪源码、素材和配置。

## 回归检查

先导入资源，再执行猎场、营地交易、波次、存档和模拟手柄测试。

```sh
godot --headless --path godot --editor --import --quit
godot --headless --path godot --script res://tests/first_hunt.gd
godot --headless --path godot --script res://tests/world_hunt.gd
godot --headless --path godot --script res://tests/controller_input.gd
```

macOS 若从官网下载 Godot，可用应用包里的 `Contents/MacOS/Godot` 替换命令中的 `godot`。
