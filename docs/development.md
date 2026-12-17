# 开发与构建

[返回项目首页](../README.md) · [素材与许可](credits.md)

项目使用 Godot 4.7.2、GDScript 和 GL Compatibility 渲染器。以下命令在仓库根目录运行，`godot` 代表本机的 Godot 可执行文件。Mac 上可以用应用包内的 `Contents/MacOS/Godot` 完整路径替换。

## 从源码运行

```sh
godot --headless --path godot --editor --import --quit
godot --path godot
```

首次导入会在本地生成资源缓存。日常开发也可以直接在 Godot 编辑器中按 F5。

## 代码导览

| 想了解的部分 | 从这里开始 |
| --- | --- |
| 场景组织与流程切换 | [主场景](../godot/main.tscn) · [流程控制](../godot/scripts/main.gd) |
| 猎人、装备和猎场数据 | [基础目录](../godot/scripts/hunt_catalog.gd) · [地区目录](../godot/scripts/region_catalog.gd) |
| 追击、自动攻击、碰撞与首领行为 | [战斗逻辑](../godot/scripts/combat.gd) · [画面绘制](../godot/scripts/arena.gd) |
| 购物和路线选择 | [营地](../godot/scripts/camp_view.gd) · [地形预览](../godot/scripts/ground_preview.gd) |
| 本局存档与长期解锁 | [存档读写](../godot/scripts/run_store.gd) · [狩猎记录](../godot/scripts/hunt_progress.gd) |

## 验证改动

完成资源导入后，可分别检查首次狩猎、猎场规则、界面交互和存档事务。

```sh
godot --headless --path godot --script res://tests/first_hunt.gd
godot --headless --path godot --script res://tests/world_hunt.gd
godot --headless --path godot --script res://tests/release_features.gd
godot --headless --path godot --script res://tests/save_transactions.gd
```

战役测试使用独立档案，按固定步长模拟移动、购物、选路和读档。需要 Python 3，`--godot` 接受可执行文件的路径。

```sh
python3 godot/tests/native_soak.py --godot "$(command -v godot)" --source --background --all-difficulties
```

使用 `--window` 替换 `--background --all-difficulties` 可在原生窗口按正常速度连续运行三局。其他专项检查见 [godot/tests](../godot/tests)。

## 在 macOS 上打包

安装与引擎版本一致的 Godot 导出模板、Python 3 和 Xcode Command Line Tools。打包脚本会编译 Mac 更新扩展，下载并验证固定版本的 Sparkle SDK。离线构建可将环境变量 `SPARKLE_ARCHIVE` 指向对应的官方 tar.xz。

```sh
python3 tools/package_release.py --godot "$(command -v godot)"
```

构建结果位于 `build/`。退出游戏后重新打包会替换同名的 `Wilderness Hunt.app`，各版本 ZIP 和构建清单可用于回退。构建脚本还会导出 Windows x64 包。

## 发布 Mac 更新

从 0.9.45 起，Mac 客户端使用 Sparkle 2 验证更新清单和安装包。运行源码和本地普通打包均无需发布私钥。正式签名需要与应用内公钥配对的钥匙串密钥。

1. 在发布机设置 `HUNT_RELEASE_NOTES`，填写本次版本说明。
2. 打包时加入 `--sign-update-feed`，或对已有包运行 `python3 tools/package_release.py --sign-existing-feed "<构建清单路径>"`。
3. 创建标签为 `v版本号` 的 GitHub Release。上传 `appcast.xml` 和 Mac ZIP，核对 ZIP 的资产名与清单中的下载地址一致。
4. 检查归档是否能下载、签名是否有效，再将该版本设为最新稳定版。使用上一版客户端验证升级、重启与读档。

[打包脚本](../tools/package_release.py) · [更新签名](../tools/macos_updates.py) · [原生扩展](../tools/macos/hunt_updater.m)
